part of 'translation_orchestrator.dart';

Future<(double cost, int tokens)> calculateActualCostImpl(
  TranslationOrchestrator orchestrator,
  String epubPath,
  List<int> selectedBatchIds,
  String model,
) async {
  final epubBook = await orchestrator.loadEpubBook(epubPath);
  final pipeline = orchestrator.epubPipelineFactory(epubBook);

  final allChapters = await pipeline.extractChapters();
  final allBatches =
      await pipeline.batchBuilder.buildTranslationBatches(allPages: allChapters);

  final selectedBatches =
      allBatches.where((batch) => selectedBatchIds.contains(batch.id)).toList();

  final selectedChapters = selectedBatches.expand((batch) => batch.chapters).toList();

  final totalContent = selectedChapters.map((c) => c.htmlContent).join('');
  final totalChars = totalContent.length;
  final chapterCount = selectedChapters.length;

  return CostEstimator.estimateCost(
    model: model,
    totalChars: totalChars,
    chapterCount: chapterCount,
  );
}
