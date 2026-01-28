import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:file_picker/file_picker.dart';

class FileInputSection extends HookWidget {
  final ValueNotifier<String?> epubPath;
  final ValueNotifier<String?> yamlPath;
  
  const FileInputSection({
    super.key,
    required this.epubPath,
    required this.yamlPath,
  });
  
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Input Files',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            
            // EPUB File Picker
            ListTile(
              leading: const Icon(Icons.book),
              title: Text(
                epubPath.value == null 
                  ? 'Select EPUB File' 
                  : _getFileName(epubPath.value!),
              ),
              subtitle: epubPath.value != null 
                ? Text(
                    epubPath.value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : null,
              trailing: const Icon(Icons.folder_open),
              onTap: () async {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['epub'],
                );
                
                if (result != null && result.files.single.path != null) {
                  epubPath.value = result.files.single.path;
                }
              },
            ),
            const Divider(),
            
            // YAML File Picker (Optional)
            ListTile(
              leading: const Icon(Icons.description),
              title: Text(
                yamlPath.value == null 
                  ? 'Select Glossary YAML (Optional)' 
                  : _getFileName(yamlPath.value!),
              ),
              subtitle: yamlPath.value != null 
                ? Text(
                    yamlPath.value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : const Text('Load existing glossary'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (yamlPath.value != null)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        yamlPath.value = null;
                      },
                    ),
                  const Icon(Icons.folder_open),
                ],
              ),
              onTap: () async {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['yaml', 'yml'],
                );
                
                if (result != null && result.files.single.path != null) {
                  yamlPath.value = result.files.single.path;
                }
              },
            ),
          ],
        ),
      ),
    );
  }
  
  String _getFileName(String path) {
    return path.split(Platform.isWindows ? '\\' : '/').last;
  }
}
