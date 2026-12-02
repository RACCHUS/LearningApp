import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/software_learning/excel_workbook_check_service.dart';
import 'package:learning_pwa/services/software_learning/workbook_file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `learning.excel_workbook_check`. Default OFF and fails closed. A UI hint
/// only: starting an attempt, opening a check and recording a result are each
/// refused by the server while the switch is off.
final excelWorkbookCheckEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningExcelWorkbookCheck,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Shown as "Experimental" until the registry marks the feature verified.
final excelWorkbookCheckExperimentalProvider = Provider<bool>((ref) {
  final setting = ref
      .watch(siteFeatureSnapshotProvider)
      .valueOrNull?[SiteFeatureKeys.learningExcelWorkbookCheck];
  return setting?.maturity != 'verified';
});

final excelWorkbookCheckApiProvider = Provider<ExcelWorkbookCheckApi>(
  (_) => SupabaseExcelWorkbookCheckApi(Supabase.instance.client),
);

final workbookPickerProvider = Provider<WorkbookPicker>(
  (_) => pickWorkbookFile,
);

final workbookPickerAvailableProvider = Provider<bool>(
  (_) => workbookPickerAvailable,
);
