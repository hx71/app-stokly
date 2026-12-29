import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_lock.dart';
import 'storage.dart';
import 'theme.dart';

/// Opens a dialog to export all shop, item, and cash data as JSON file or clipboard text.
Future<void> showExportBackupDialog(
  BuildContext context,
  StoklyStorage storage,
) => showDialog<void>(
  context: context,
  builder: (_) => _ExportBackupDialog(storage: storage),
);

/// Opens a dialog to import a JSON backup from a `.json` file or pasted text.
Future<ShopProfile?> showImportBackupDialog(
  BuildContext context,
  StoklyStorage storage, {
  AppLock? lock,
}) => showDialog<ShopProfile>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ImportBackupDialog(storage: storage, lock: lock),
);

class _ExportBackupDialog extends StatefulWidget {
  const _ExportBackupDialog({required this.storage});

  final StoklyStorage storage;

  @override
  State<_ExportBackupDialog> createState() => _ExportBackupDialogState();
}

class _ExportBackupDialogState extends State<_ExportBackupDialog> {
  static const _clipboardMaxBytes = 500 * 1024;
  late final Future<({String json, int itemCount, int cashCount, int byteSize})>
  _backup = _load();
  bool _working = false;
  String? _error;

  Future<({String json, int itemCount, int cashCount, int byteSize})>
  _load() async {
    final result = await widget.storage.exportBackup();
    return (
      json: result.json,
      itemCount: result.itemCount,
      cashCount: result.cashCount,
      byteSize: utf8.encode(result.json).length,
    );
  }

  String _backupFileName() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}';
    return 'stokly-backup-$stamp.json';
  }

  Future<void> _saveFile(String json) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final bytes = Uint8List.fromList(utf8.encode(json));
      final savedUri = await AppLock.runExternalActivity(
        () => FilePicker.saveFile(
          dialogTitle: 'Simpan cadangan Stokly',
          fileName: _backupFileName(),
          bytes: bytes,
          mimeType: 'application/json',
        ),
      );
      if (!mounted) return;
      if (savedUri == null) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('File cadangan berhasil disimpan.')),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'File cadangan gagal disimpan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _copyClipboard(String json, int byteSize) async {
    if (_working) return;
    if (byteSize > _clipboardMaxBytes) {
      setState(
        () => _error =
            'Ukuran cadangan terlalu besar untuk clipboard. Gunakan "Simpan file (.json)".',
      );
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await Clipboard.setData(ClipboardData(text: json));
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('Cadangan data disalin ke clipboard.')),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Gagal menyalin cadangan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      constraints: StoklyTheme.formDialogConstraints,
      insetPadding: StoklyTheme.formDialogInset,
      contentPadding: StoklyTheme.formDialogContent,
      scrollable: true,
      title: const Row(
        children: [
          StoklyIconBadge(
            icon: Icons.file_download_outlined,
            color: StoklyTheme.forest,
            background: StoklyTheme.stockBg,
            size: 38,
            iconSize: 19,
            radius: 11,
          ),
          SizedBox(width: 12),
          Expanded(child: Text('Ekspor data')),
        ],
      ),
      content:
          FutureBuilder<
            ({String json, int itemCount, int cashCount, int byteSize})
          >(
            future: _backup,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'Data gagal disiapkan untuk ekspor. Coba lagi.',
              style: TextStyle(color: StoklyTheme.expenseColor),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StoklyTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                  border: Border.all(color: StoklyTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Isi cadangan',
                      style: TextStyle(
                        color: StoklyTheme.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Profil toko · ${data.itemCount} barang · ${data.cashCount} transaksi kas',
                      style: const TextStyle(
                        color: StoklyTheme.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: StoklyTheme.expenseColor,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _working ? null : () => _saveFile(data.json),
                icon: const Icon(Icons.save_alt_rounded, size: 19),
                label: const Text('Simpan file (.json)'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _working
                    ? null
                    : () => _copyClipboard(data.json, data.byteSize),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  side: const BorderSide(color: StoklyTheme.borderStrong),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  foregroundColor: StoklyTheme.forest,
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Salin ke clipboard'),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: _working ? null : () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog({required this.storage, this.lock});

  final StoklyStorage storage;
  final AppLock? lock;

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  final _jsonController = TextEditingController();
  final _pinController = TextEditingController();
  String? _fileName;
  String? _fileJson;
  bool _working = false;
  String? _error;

  bool get _requiresPin => widget.lock?.enabled ?? false;

  @override
  void dispose() {
    _jsonController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_working) return;
    setState(() => _error = null);
    try {
      final files = await AppLock.runExternalActivity(
        () => FilePicker.pickFiles(
          dialogTitle: 'Pilih file cadangan Stokly',
          type: FileType.custom,
          allowedExtensions: const ['json'],
        ),
      );
      if (!mounted || files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      final text = utf8.decode(bytes);
      decodeStoklyBackup(text);
      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _fileJson = text;
        _jsonController.clear();
      });
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'File gagal dibaca. Pastikan file JSON valid.');
      }
    }
  }

  Future<void> _submit() async {
    if (_working) return;
    final raw = (_fileJson ?? _jsonController.text).trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Pilih file .json atau tempel teks cadangan.');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      if (_requiresPin) {
        final pin = _pinController.text;
        final pinError = AppLock.pinPattern.hasMatch(pin)
            ? await widget.lock!.check(pin)
            : 'Masukkan 6 digit PIN.';
        if (pinError != null) {
          if (mounted) setState(() => _error = pinError);
          return;
        }
      }
      final profile = await widget.storage.importBackupJson(raw);
      if (mounted) Navigator.pop(context, profile);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Data gagal diimpor. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_working,
      child: AlertDialog(
        constraints: StoklyTheme.formDialogConstraints,
        insetPadding: StoklyTheme.formDialogInset,
        contentPadding: StoklyTheme.formDialogContent,
        scrollable: true,
        title: const Row(
          children: [
            StoklyIconBadge(
              icon: Icons.file_upload_outlined,
              color: StoklyTheme.capitalColor,
              background: StoklyTheme.capitalBg,
              size: 38,
              iconSize: 19,
              radius: 11,
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Impor data')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: StoklyTheme.warningBg,
                borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                border: Border.all(
                  color: StoklyTheme.warningColor.withValues(alpha: 0.25),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: StoklyTheme.warningColor,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mengimpor cadangan akan mengganti seluruh data toko saat ini.',
                      style: TextStyle(
                        color: StoklyTheme.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _working ? null : _pickFile,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                side: const BorderSide(color: StoklyTheme.borderStrong),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                foregroundColor: StoklyTheme.forest,
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
              icon: const Icon(Icons.folder_open_outlined, size: 19),
              label: const Text('Pilih file (.json)'),
            ),
            if (_fileName != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: StoklyTheme.stockBg,
                  borderRadius: BorderRadius.circular(StoklyTheme.radiusSm),
                  border: Border.all(color: StoklyTheme.borderStrong),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      size: 17,
                      color: StoklyTheme.forest,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _fileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: StoklyTheme.forest,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus file terpilih',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: _working
                          ? null
                          : () => setState(() {
                              _fileName = null;
                              _fileJson = null;
                            }),
                      icon: const Icon(
                        Icons.close,
                        size: 16,
                        color: StoklyTheme.forest,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              TextField(
                controller: _jsonController,
                enabled: !_working,
                maxLines: 4,
                minLines: 3,
                decoration: StoklyTheme.fieldDecoration(
                  label: 'Atau tempel JSON cadangan',
                  hint: '{"app":"stokly","version":1,...}',
                ),
              ),
            ],
            if (_requiresPin) ...[
              const SizedBox(height: 12),
              PinField(controller: _pinController, label: 'PIN saat ini'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: StoklyTheme.expenseColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _working ? null : () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _working ? null : _submit,
            child: Text(_working ? 'Mengimpor…' : 'Impor data'),
          ),
        ],
      ),
    );
  }
}
