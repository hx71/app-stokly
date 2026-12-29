import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'app_lock.dart';
import 'theme.dart';

class StockPhotoField extends StatefulWidget {
  const StockPhotoField({
    super.key,
    required this.photo,
    required this.onChanged,
  });

  final Uint8List? photo;
  final ValueChanged<Uint8List?> onChanged;

  @override
  State<StockPhotoField> createState() => _StockPhotoFieldState();
}

class _StockPhotoFieldState extends State<StockPhotoField> {
  bool _picking = false;
  String? _error;

  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await AppLock.runExternalActivity(
        () => ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 640,
          maxHeight: 640,
          imageQuality: 75,
          requestFullMetadata: false,
        ),
      );
      if (file == null || !mounted) return;
      if (await file.length() > 768 * 1024) {
        if (mounted) {
          setState(() => _error = 'Foto terlalu besar. Pilih foto lain.');
        }
        return;
      }
      final photo = await file.readAsBytes();
      if (!mounted) return;
      if (photo.isEmpty) {
        setState(() => _error = 'Foto tidak dapat dibaca. Pilih foto lain.');
        return;
      }
      widget.onChanged(photo);
    } catch (_) {
      if (mounted) setState(() => _error = 'Foto gagal dipilih. Coba lagi.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormField<Uint8List>(
    validator: (_) => _picking ? 'Tunggu foto selesai dimuat.' : null,
    builder: (field) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StoklyTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StoklyTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Foto barang (opsional)',
            style: TextStyle(
              color: StoklyTheme.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.photo != null)
                StockPhotoThumbnail(photo: widget.photo, size: 52),
              OutlinedButton.icon(
                onPressed: _picking ? null : _pick,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(
                  _picking
                      ? 'Memuat foto…'
                      : widget.photo == null
                      ? 'Pilih foto'
                      : 'Ganti foto',
                ),
              ),
              if (widget.photo != null)
                IconButton(
                  tooltip: 'Hapus foto',
                  onPressed: _picking ? null : () => widget.onChanged(null),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: StoklyTheme.expenseColor,
                  ),
                ),
            ],
          ),
          if ((_error ?? (_picking ? field.errorText : null))
              case final message?) ...[
            const SizedBox(height: 6),
            Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class StockPhotoThumbnail extends StatelessWidget {
  const StockPhotoThumbnail({
    super.key,
    required this.photo,
    required this.size,
    this.placeholder,
  });

  final Uint8List? photo;
  final double size;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final bytes = photo;
    final fallback =
        placeholder ?? const Icon(Icons.image_not_supported_outlined);
    if (bytes == null) return fallback;
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          bytes,
          fit: BoxFit.cover,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}
