import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  bool _loading = false;
  Map<String, dynamic>? _lastResult;

  Future<void> _pickAndAnalyze() async {
    if (_loading) return;
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;

    setState(() => _loading = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        withData: true,
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
      );
      final file = res?.files.single;
      if (file == null) return;

      Uint8List? bytes = file.bytes;
      if (bytes == null) {
        throw Exception('Le fichier sélectionné ne fournit pas les bytes.');
      }

      final filename = file.name;
      final ext = p.extension(filename).replaceFirst('.', '').toLowerCase();
      final contentType = lookupMimeType(filename) ?? _fallbackMime(ext);

      final client = ref.read(supabaseClientProvider);
      final bucket = client.storage.from('bills');

      final objectPath =
          '${user.id}/${DateTime.now().millisecondsSinceEpoch}_$filename';

      await bucket.uploadBinary(
        objectPath,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: true),
      );

      final edge = EdgeFunctionsService(client);
      final analysis = await edge.invokeJson(
        'analyze-bill',
        body: {
          'bucket': 'bills',
          'path': objectPath,
          'filename': filename,
          'contentType': contentType,
        },
      );

      setState(() => _lastResult = analysis);
    } on StorageException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Upload error: ${e.message}')));
    } on FunctionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('IA error: $e')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fallbackMime(String ext) {
    return switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.receipt_long),
            title: const Text('Importer une facture (PDF/Image)'),
            subtitle: const Text('Upload → analyse IA → extraction des infos.'),
            trailing: FilledButton(
              onPressed: _loading ? null : _pickAndAnalyze,
              child: Text(_loading ? '…' : 'Importer'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_lastResult != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                const JsonEncoder.withIndent('  ').convert(_lastResult),
              ),
            ),
          ),
      ],
    );
  }
}
