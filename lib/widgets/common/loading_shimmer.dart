import 'package:material_ui/material_ui.dart';
import 'package:shimmer/shimmer.dart';

/// Shimmer placeholder matching a TaskCard (160px height).
class TaskCardShimmer extends StatelessWidget {
  const TaskCardShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFEBECF0),
      highlightColor: const Color(0xFFF5F5F8),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        height: 160,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }
}

/// Shimmer placeholder for stat cards.
class StatCardShimmer extends StatelessWidget {
  const StatCardShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFEBECF0),
      highlightColor: const Color(0xFFF5F5F8),
      child: Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }
}

/// Generic shimmer list builder showing [count] placeholder cards.
class ShimmerList extends StatelessWidget {
  final int count;
  final Widget child;

  const ShimmerList({super.key, this.count = 5, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: count,
      itemBuilder: (_, __) => child,
    );
  }
}

/// Shimmer grid for stat cards.
class ShimmerGrid extends StatelessWidget {
  final int count;
  final double childAspectRatio;

  const ShimmerGrid({
    super.key,
    this.count = 8,
    this.childAspectRatio = 1.2,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      itemCount: count,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: childAspectRatio,
      ),
      itemBuilder: (_, __) => const StatCardShimmer(),
    );
  }
}