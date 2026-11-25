import 'package:flutter/material.dart';


/// The store's mark: the logo the admin uploaded in the web panel, or the
/// two-letter initials mark that ships with the app.
///
/// The picture is a network image, so it can be missing, slow or unreachable;
/// whatever goes wrong, the bag is drawn instead and the header is
/// never left with a hole or a broken-image icon.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.logoUrl, this.size = 34});

  final String? logoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = logoUrl;
    if (url == null || url.isEmpty) return _initials(context);

    return SizedBox(
      width: size,
      height: size,
      child: Image.network(
        url,
        key: const Key('brand-logo'),
        fit: BoxFit.contain,
        // A slow link shows the initials until the picture arrives, which also
        // keeps the header from jumping.
        frameBuilder: (context, child, frame, sync) =>
            frame == null && !sync ? _initials(context) : child,
        errorBuilder: (context, _, __) => _initials(context),
      ),
    );
  }

  /// The shipped mark: the Grozi bag. (The method keeps its old name; it is what is drawn when
  /// no logo has been uploaded or it cannot load.)
  Widget _initials(BuildContext context) {
    return SizedBox(
      key: const Key('brand-initials'),
      width: size,
      height: size,
      child: Image.asset('assets/brand/grozi_mark.png', fit: BoxFit.contain),
    );
  }
}
