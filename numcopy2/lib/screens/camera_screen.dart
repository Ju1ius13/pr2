import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:vibration/vibration.dart';
import '../services/text_processor.dart';
import '../services/usage_service.dart';
import 'paywall_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  final _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
  final _stabilizer = ValueStabilizer(requiredFrames: 4);

  bool _isProcessing = false;
  String? _stableValue;
  String? _pendingValue;
  Rect? _detectedRect;

  // UI state
  bool _copied = false;
  int _copyCount = 0;
  bool _isUnlocked = false;
  bool _showSoftBanner = false;
  int _remainingFree = UsageService.freeLimit;

  Timer? _copyResetTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    _loadUsage();
  }

  Future<void> _loadUsage() async {
    final count = await UsageService.getCopyCount();
    final unlocked = await UsageService.isUnlocked();
    final remaining = await UsageService.remaining();
    if (mounted) {
      setState(() {
        _copyCount = count;
        _isUnlocked = unlocked;
        _remainingFree = remaining;
        _showSoftBanner = UsageService.shouldShowSoftBanner(count);
      });
    }
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return;

    final back = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    _controller = CameraController(
      back,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21,
    );

    await _controller!.initialize();
    if (!mounted) return;

    setState(() {});
    _controller!.startImageStream(_processFrame);
  }

  void _processFrame(CameraImage image) async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final inputImage = _inputImageFromCameraImage(image);
      if (inputImage == null) {
        _isProcessing = false;
        return;
      }

      final recognized = await _textRecognizer.processImage(inputImage);
      final size = MediaQuery.of(context).size;
      final centerX = size.width / 2;
      final centerY = size.height / 2;

      String? best;
      Rect? bestRect;
      double bestDist = double.infinity;

      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          final raw = line.text;
          final filtered = TextProcessor.filter(raw);

          // Must have at least 4 alphanumeric chars to be relevant
          final digits = filtered.replaceAll(RegExp(r'[^A-Z0-9]'), '');
          if (digits.length < 4) continue;

          final bb = line.boundingBox;
          final midX = bb.left + bb.width / 2;
          final midY = bb.top + bb.height / 2;
          final dist = _dist(midX, midY, centerX, centerY);

          if (dist < bestDist) {
            bestDist = dist;
            best = filtered;
            bestRect = bb;
          }
        }
      }

      final confirmed = _stabilizer.feed(best);

      if (mounted) {
        setState(() {
          _pendingValue = best;
          if (confirmed != null) {
            _stableValue = confirmed;
          }
          _detectedRect = bestRect;
        });
      }
    } catch (_) {
      // Ignore frame errors
    } finally {
      _isProcessing = false;
    }
  }

  double _dist(double x1, double y1, double x2, double y2) {
    return ((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2));
  }

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    final camera = _controller?.description;
    if (camera == null) return null;

    final rotation = InputImageRotationValue.fromRawValue(
          camera.sensorOrientation,
        ) ??
        InputImageRotation.rotation0deg;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _onCopy() async {
    if (_stableValue == null) return;

    // Check paywall
    final newCount = await UsageService.incrementCount();
    final unlocked = await UsageService.isUnlocked();

    if (!unlocked && UsageService.shouldShowPaywall(newCount)) {
      // Hard paywall
      if (mounted) {
        await _controller?.stopImageStream();
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PaywallScreen(
            isHardBlock: true,
            onUnlock: _handleUnlock,
          ),
        ));
      }
      return;
    }

    // Soft banner logic
    final remaining = await UsageService.remaining();
    if (mounted) {
      setState(() {
        _copyCount = newCount;
        _remainingFree = remaining;
        _showSoftBanner =
            !unlocked && UsageService.shouldShowSoftBanner(newCount);
      });
    }

    // Show soft paywall warning (count == 8 or 9, not unlocked)
    if (!unlocked && newCount == UsageService.softWarnAt) {
      _showSoftPaywallDialog();
    }

    // Actually copy
    await Clipboard.setData(ClipboardData(text: _stableValue!));

    try {
      final hasVibration = await Vibration.hasVibrator() ?? false;
      if (hasVibration) Vibration.vibrate(duration: 50);
    } catch (_) {}

    if (mounted) {
      setState(() => _copied = true);
      _copyResetTimer?.cancel();
      _copyResetTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = false);
      });
    }
  }

  void _showSoftPaywallDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => PaywallScreen(
        isHardBlock: false,
        onUnlock: () {
          Navigator.pop(context);
          _handleUnlock();
        },
        onLater: () => Navigator.pop(context),
      ),
    );
  }

  void _handleUnlock() async {
    // In production: trigger in-app purchase here
    // For MVP/test: simulate unlock
    await UsageService.unlock();
    if (mounted) {
      setState(() {
        _isUnlocked = true;
        _showSoftBanner = false;
      });
      Navigator.of(context).popUntil((r) => r.isFirst);
      _controller?.startImageStream(_processFrame);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _controller?.stopImageStream();
      _controller?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _textRecognizer.close();
    _copyResetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Camera preview
          _buildCameraPreview(),

          // Dimming overlay
          if (_detectedRect != null) _buildDimmingOverlay(),

          // Detection bounding box
          if (_detectedRect != null) _buildBoundingBox(),

          // Bottom panel
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildBottomPanel(),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraPreview() {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
      );
    }
    return CameraPreview(_controller!);
  }

  Widget _buildDimmingOverlay() {
    return CustomPaint(
      painter: _DimmingPainter(rect: _detectedRect!),
    );
  }

  Widget _buildBoundingBox() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 80),
      curve: Curves.easeOut,
      left: _detectedRect!.left - 8,
      top: _detectedRect!.top - 8,
      width: _detectedRect!.width + 16,
      height: _detectedRect!.height + 16,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: const Color(0xFF7C3AED),
            width: 2.5,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  Widget _buildBottomPanel() {
    final padding = MediaQuery.of(context).padding;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, padding.bottom + 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black, Colors.transparent],
          stops: [0.6, 1.0],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Soft banner
          if (_showSoftBanner && !_isUnlocked)
            _SoftBanner(remaining: _remainingFree),

          const SizedBox(height: 8),

          // Result value
          if (_stableValue != null)
            Text(
              _stableValue!,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            )
          else
            Text(
              _pendingValue != null ? 'Detecting...' : 'Point at a number',
              style: TextStyle(
                color: Colors.white.withOpacity(0.4),
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
            ),

          const SizedBox(height: 14),

          // Copy button
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _stableValue != null ? _onCopy : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _copied
                    ? const Color(0xFF22C55E)
                    : const Color(0xFF7C3AED),
                disabledBackgroundColor: Colors.white.withOpacity(0.1),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: Text(
                _copied ? '✓ Copied' : 'Copy',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Dimming overlay painter
class _DimmingPainter extends CustomPainter {
  final Rect rect;
  _DimmingPainter({required this.rect});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withOpacity(0.5);
    final fullRect = Rect.fromLTWH(0, 0, size.width, size.height);
    final path = Path()
      ..addRect(fullRect)
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left - 8, rect.top - 8, rect.right + 8, rect.bottom + 8),
        const Radius.circular(8),
      ))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_DimmingPainter old) => old.rect != rect;
}

// Soft banner widget
class _SoftBanner extends StatelessWidget {
  final int remaining;
  const _SoftBanner({required this.remaining});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF7C3AED).withOpacity(0.18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF7C3AED).withOpacity(0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFFA78BFA), size: 15),
          const SizedBox(width: 7),
          Text(
            '$remaining free scan${remaining == 1 ? '' : 's'} left  ·  ',
            style: const TextStyle(
              color: Color(0xFFA78BFA),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          GestureDetector(
            onTap: () {
              // Show paywall
            },
            child: const Text(
              'Unlock →',
              style: TextStyle(
                color: Color(0xFF7C3AED),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
