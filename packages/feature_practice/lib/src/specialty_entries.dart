import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';

import 'confusable_drill.dart';
import 'paraphrase_drill.dart';

/// 练习页底部的两个专项入口，独立暴露以便 widget 测试直接驱动。
class SpecialtyEntryButtons extends StatelessWidget {
  const SpecialtyEntryButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.practice.ieltsDrills,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => showParaphraseDrill(context),
          icon: const Icon(Icons.swap_horiz),
          label: Text(t.practice.synonymEntry),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => showConfusableDrill(context),
          icon: const Icon(Icons.compare_arrows),
          label: Text(t.practice.confusableEntry),
        ),
      ],
    );
  }
}
