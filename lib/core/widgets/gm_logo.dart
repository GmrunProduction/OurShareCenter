import 'package:flutter/material.dart';

class GmLogo extends StatelessWidget {
  final double height;
  final double? width;

  const GmLogo({super.key, this.height = 26, this.width});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final assetPath = isDark
        ? 'assets/images/gm_logo_dark.png'
        : 'assets/images/gm_logo_light.png';

    // ตัวอักษร GM แนวนอนกินสัดส่วน ~92% x ~42% ของไฟล์สี่เหลี่ยม 1000x1000
    // จึงซูมและ ClipRect ตัดพื้นที่ว่างโปร่งใสบน-ล่างออกให้โลโก้ใหญ่เต็มตา
    final boxWidth = width ?? (height * 2.15);

    return SizedBox(
      width: boxWidth,
      height: height,
      child: ClipRect(
        child: Transform.scale(
          scale: 2.1,
          child: Image.asset(
            assetPath,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => Center(
              child: Text(
                'GM',
                style: TextStyle(
                  fontSize: height * 0.85,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
