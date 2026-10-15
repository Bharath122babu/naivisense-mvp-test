import 'package:flutter/material.dart';

import 'package:naivisense/data/models/home_plan.dart';

class GuidelineCard extends StatelessWidget {
  const GuidelineCard({super.key, required this.guideline});

  final HomePlanGuideline guideline;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  guideline.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),

              if (guideline.category.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    guideline.category,
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
                  ),
                ),
            ],
          ),

          if (guideline.description.isNotEmpty) ...[
            const SizedBox(height: 5),

            Text(
              guideline.description,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
          ],
        ],
      ),
    );
  }
}
