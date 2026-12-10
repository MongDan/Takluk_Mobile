import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class TaklukSegmentedControl extends StatelessWidget {
  final List<String> segments;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const TaklukSegmentedControl({
    super.key,
    required this.segments,
    required this.selectedIndex,
    required this.onChanged,
  });

  static const Duration _animationDuration = Duration(milliseconds: 320);
  static const Curve _animationCurve = Curves.easeInOutCubic;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final segmentWidth = constraints.maxWidth / segments.length;
        // Posisi "pill" aktif: -1 = segmen paling kiri, +1 = segmen paling kanan.
        final pillAlignmentX =
            segments.length > 1 ? (2 * selectedIndex) / (segments.length - 1) - 1 : 0.0;

        return Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: TaklukColors.tint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Indikator aktif yang meluncur halus antar segmen.
              AnimatedAlign(
                duration: _animationDuration,
                curve: _animationCurve,
                alignment: Alignment(pillAlignmentX, 0),
                child: Container(
                  width: segmentWidth,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: TaklukGradients.primary,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: TaklukColors.primary.withOpacity(0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: List.generate(segments.length, (index) {
                  final isActive = index == selectedIndex;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(index),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: _animationDuration,
                          curve: _animationCurve,
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isActive
                                ? Colors.white
                                : TaklukColors.primary,
                          ),
                          child: Text(segments[index]),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        );
      },
    );
  }
}
