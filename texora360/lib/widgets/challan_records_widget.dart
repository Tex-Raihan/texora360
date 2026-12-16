import 'package:flutter/material.dart';
import '../data/mock_challan_records.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'buttons.dart';
import 'universal_table_widget.dart';

/// "Challan Records" popup — a header bar (title, Export, Print, close) over
/// [ChallanTableWidget]. The table itself lives in universal_table_widget.dart
/// per the app's "one universal table" rule; this file only owns the dialog
/// chrome around it.
class ChallanRecordsDialog extends StatelessWidget {
  const ChallanRecordsDialog({super.key});

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                color: const Color(0x1A000000),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Row(
                  children: [
                    Text(
                      'Challan Records',
                      style: AppTextStyles.pageTitle.copyWith(fontSize: 18, fontWeight: FontWeight.w500),
                    ),
                    const Spacer(),
                    SecondaryButton(
                      label: 'Export',
                      icon: Icons.file_download_outlined,
                      onPressed: () => _toast(context, 'Export is not wired up yet'),
                    ),
                    const SizedBox(width: 10),
                    SecondaryButton(
                      label: 'Print',
                      icon: Icons.print_outlined,
                      onPressed: () => _toast(context, 'Print is not wired up yet'),
                    ),
                    const SizedBox(width: 16),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(Icons.close, size: 22, color: AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: ChallanTableWidget(records: mockChallanRecords, totals: mockChallanTotals),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
