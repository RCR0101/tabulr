import 'package:flutter/material.dart';

import '../../utils/area_accent.dart';
import '../common/guided_steps.dart';

/// A record with nothing in it: the two ways to fill it, and nothing else.
class CgpaFirstVisit extends StatelessWidget {
  const CgpaFirstVisit({super.key, required this.onImport, required this.onByHand});
  final VoidCallback onImport, onByHand;

  @override
  Widget build(BuildContext context) {
    final accent = AreaAccent.of(context);
    return Center(
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const StepHeading("Let's work out your CGPA", under: 'How do you want to add your grades?'),
              const SizedBox(height: 24),
              ChoiceCard(
                title: 'Import your performance sheet',
                detail: 'Every semester at once, from the PDF on ERP',
                leading: Icon(Icons.picture_as_pdf_outlined, color: accent),
                strong: true,
                onTap: onImport,
              ),
              ChoiceCard(
                title: 'Add courses by hand',
                detail: 'One semester at a time',
                leading: Icon(Icons.edit_outlined, color: accent),
                onTap: onByHand,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
