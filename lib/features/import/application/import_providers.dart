import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:projet_univers/core/result/result.dart';
import 'package:projet_univers/features/import/application/import_obsidian.dart';

/// Importe un coffre Obsidian (dans un isolate) ; remplaçable dans les
/// tests de widgets, où les isolates et les vrais fichiers ne
/// conviennent pas.
typedef ImporteurObsidian = Future<Result<BilanImport>> Function({
  required String source,
  required String dossierParent,
});

final Provider<ImporteurObsidian> importeurObsidianProvider =
    Provider<ImporteurObsidian>(
      (Ref ref) => ImportObsidian.importerEnArrierePlan,
    );
