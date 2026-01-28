import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:epubx/epubx.dart';
import 'dart:io';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';

class ChapterSelectionWidget extends HookWidget {
  final String epubPath;
  final ValueNotifier<Set<int>> selectedChapters;
  
  const ChapterSelectionWidget({
    super.key,
    required this.epubPath,
    required this.selectedChapters,
  });
  
  @override
  Widget build(BuildContext context) {
    final chapterCount = useState<int>(0);
    final selectAll = useState<bool>(false);
    
    useEffect(() {
      // Load EPUB and extract chapter count
      Future<void> loadChapters() async {
        try {
          final file = File(epubPath);
          final bytes = await file.readAsBytes();
          final book = await EpubReader.readBook(bytes);
          final pipeline = EpubPipelineRefactored(book: book);
          final chapters = await pipeline.extractChapters();
          chapterCount.value = chapters.length;
        } catch (e) {
          // On error, keep placeholder
          chapterCount.value = 10;
        }
      }

      loadChapters();
      return null;
    }, [epubPath]);
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Chapter Selection',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton.icon(
                  icon: Icon(selectAll.value ? Icons.deselect : Icons.select_all),
                  label: Text(selectAll.value ? 'Deselect All' : 'Select All'),
                  onPressed: () {
                    if (selectAll.value) {
                      selectedChapters.value = {};
                    } else {
                      selectedChapters.value = Set.from(
                        List.generate(chapterCount.value, (i) => i + 1),
                      );
                    }
                    selectAll.value = !selectAll.value;
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            if (chapterCount.value > 0)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(chapterCount.value, (index) {
                  final chapter = index + 1;
                  final isSelected = selectedChapters.value.contains(chapter);
                  
                  return FilterChip(
                    label: Text('Chapter $chapter'),
                    selected: isSelected,
                    onSelected: (selected) {
                      final newSelection = Set<int>.from(selectedChapters.value);
                      if (selected) {
                        newSelection.add(chapter);
                      } else {
                        newSelection.remove(chapter);
                      }
                      selectedChapters.value = newSelection;
                      selectAll.value = newSelection.length == chapterCount.value;
                    },
                  );
                }),
              )
            else
              const Center(
                child: CircularProgressIndicator(),
              ),
            
            const SizedBox(height: 8),
            Text(
              '${selectedChapters.value.length} of ${chapterCount.value} chapters selected',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
