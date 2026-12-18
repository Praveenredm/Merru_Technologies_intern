import 'package:material_ui/material_ui.dart';

/// Displays a contact's network avatar with graceful fallback to initials
/// when offline or when the URL is missing/invalid.
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.initials,
    this.imageUrl,
    this.radius = 22,
  });

  final String initials;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasValidUrl =
        imageUrl != null && imageUrl!.trim().isNotEmpty && imageUrl!.startsWith('http');

    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: colorScheme.primaryContainer,
      child: Text(
        initials,
        style: TextStyle(
          color: colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
          fontSize: radius * 0.72,
        ),
      ),
    );

    if (!hasValidUrl) {
      return fallback;
    }

    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          imageUrl!,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return fallback;
          },
        ),
      ),
    );
  }
}
