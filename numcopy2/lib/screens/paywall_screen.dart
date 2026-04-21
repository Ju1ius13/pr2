import 'package:flutter/material.dart';
import '../services/usage_service.dart';

class PaywallScreen extends StatelessWidget {
  final bool isHardBlock; // true = no "Later", false = show "Later"
  final VoidCallback onUnlock;
  final VoidCallback? onLater;

  const PaywallScreen({
    super.key,
    required this.isHardBlock,
    required this.onUnlock,
    this.onLater,
  });

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.of(context).padding;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28.0),
          child: Column(
            children: [
              const Spacer(),
              // Icon
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.flash_on_rounded,
                  color: Color(0xFF7C3AED),
                  size: 40,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                isHardBlock
                    ? 'Your free scans\nare finished'
                    : 'Enjoying NumCopy?',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isHardBlock
                    ? 'Unlock unlimited scanning\nfor a one-time purchase.'
                    : 'You\'ve used all your free scans.\nUnlock full access instantly.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.55),
                  fontSize: 16,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              // Feature bullets
              _FeatureRow(icon: Icons.all_inclusive, text: 'Unlimited scans'),
              _FeatureRow(icon: Icons.bolt, text: 'One-time payment, no subscription'),
              _FeatureRow(icon: Icons.lock_open_rounded, text: 'Unlock forever'),
              const Spacer(),
              // Unlock button
              SizedBox(
                width: double.infinity,
                height: 58,
                child: ElevatedButton(
                  onPressed: onUnlock,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Unlock for \$1.99',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (!isHardBlock && onLater != null) ...[
                const SizedBox(height: 14),
                TextButton(
                  onPressed: onLater,
                  child: Text(
                    'Later',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
              SizedBox(height: padding.bottom > 0 ? 8 : 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _FeatureRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF7C3AED), size: 20),
          const SizedBox(width: 12),
          Text(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
