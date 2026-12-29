import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'app_lock.dart';
import 'backup_dialogs.dart';
import 'rupiah.dart';
import 'stock_item_photo.dart';
import 'storage.dart';
import 'theme.dart';

class ShopProfileScreen extends StatefulWidget {
  const ShopProfileScreen({
    super.key,
    required this.profile,
    required this.storage,
    required this.lock,
    required this.onSaved,
    required this.onReset,
    required this.onImported,
  });

  final ShopProfile profile;
  final StoklyStorage storage;
  final AppLock lock;
  final ValueChanged<ShopProfile> onSaved;
  final VoidCallback onReset;
  final ValueChanged<ShopProfile> onImported;

  @override
  State<ShopProfileScreen> createState() => _ShopProfileScreenState();
}

class _ShopProfileScreenState extends State<ShopProfileScreen> {
  final _form = GlobalKey<FormState>();
  late ShopProfile _profile = widget.profile;
  late final _name = TextEditingController(text: widget.profile.name);
  late final _category = TextEditingController(text: widget.profile.category);
  bool _saving = false;
  late Future<int> _archivedCount = _loadArchivedCount();

  Future<int> _loadArchivedCount() async {
    final rows = await widget.storage.items(
      includePhotos: false,
      includeArchived: true,
    );
    return rows.where((row) => (row['archived'] as int? ?? 0) == 1).length;
  }

  Future<void> _openArchived() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArchivedItemsScreen(storage: widget.storage),
      ),
    );
    if (mounted) {
      setState(() => _archivedCount = _loadArchivedCount());
    }
  }

  Future<void> _export() => showExportBackupDialog(context, widget.storage);

  Future<void> _import() async {
    final profile = await showImportBackupDialog(
      context,
      widget.storage,
      lock: widget.lock,
    );
    if (!mounted || profile == null) return;
    final messenger = ScaffoldMessenger.of(context);
    widget.onImported(profile);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('Data toko berhasil diimpor.')),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final profile = (name: _name.text.trim(), category: _category.text.trim());
    setState(() => _saving = true);
    try {
      await widget.storage.updateShop(profile);
      if (!mounted) return;
      setState(() => _profile = profile);
      widget.onSaved(profile);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profil toko disimpan.')));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil gagal disimpan. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _settings({bool remove = false}) {
    showDialog<void>(
      context: context,
      builder: (_) => _PinSettings(lock: widget.lock, remove: remove),
    );
  }

  Future<void> _reset() async {
    final pinCleared = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ResetDialog(storage: widget.storage, lock: widget.lock),
    );
    if (!mounted || pinCleared == null) return;
    widget.onReset();
    Navigator.of(context).pop();
    if (!pinCleared) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Data toko dihapus. PIN masih aktif karena gagal dihapus.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(titleSpacing: 16, title: const Text('Profil')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              children: [
                const Text(
                  'Profil toko',
                  style: TextStyle(
                    color: StoklyTheme.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  StoklyTheme.forest,
                                  StoklyTheme.forestLight,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(
                                StoklyTheme.radiusSm,
                              ),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.asset(
                                    'assets/stokly-icon.png',
                                    width: 30,
                                    height: 30,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _profile.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        _profile.category,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: StoklyTheme.mint.withValues(
                                            alpha: 0.88,
                                          ),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _name,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            decoration: StoklyTheme.fieldDecoration(
                              label: 'Nama toko',
                              icon: Icons.storefront_outlined,
                            ),
                            validator: (value) => value!.trim().isEmpty
                                ? 'Masukkan nama toko.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _category,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: StoklyTheme.fieldDecoration(
                              label: 'Kategori toko',
                              icon: Icons.category_outlined,
                            ),
                            validator: (value) => value!.trim().isEmpty
                                ? 'Masukkan kategori toko.'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _saving ? null : _save,
                            child: Text(
                              _saving ? 'Menyimpan…' : 'Simpan profil',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ListenableBuilder(
                  listenable: widget.lock,
                  builder: (context, _) {
                    final enabled = widget.lock.enabled;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Keamanan',
                              style: TextStyle(
                                color: StoklyTheme.ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: enabled
                                    ? StoklyTheme.incomeBg
                                    : StoklyTheme.surfaceAlt,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: enabled
                                      ? StoklyTheme.incomeColor.withValues(
                                          alpha: 0.25,
                                        )
                                      : StoklyTheme.border,
                                ),
                              ),
                              child: Text(
                                enabled ? 'PIN aktif' : 'PIN nonaktif',
                                style: TextStyle(
                                  color: enabled
                                      ? StoklyTheme.incomeColor
                                      : StoklyTheme.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                leading: const StoklyIconBadge(
                                  icon: Icons.password_outlined,
                                  color: StoklyTheme.forest,
                                  background: StoklyTheme.stockBg,
                                ),
                                title: Text(
                                  enabled ? 'Ubah PIN' : 'Aktifkan PIN',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: StoklyTheme.ink,
                                  ),
                                ),
                                subtitle: Text(
                                  enabled
                                      ? 'Kunci PIN aktif'
                                      : 'Lindungi akses ke Stokly dengan 6 digit PIN',
                                  style: const TextStyle(
                                    color: StoklyTheme.muted,
                                    fontSize: 13,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right,
                                  color: StoklyTheme.muted,
                                ),
                                onTap: _settings,
                              ),
                              if (enabled) ...[
                                const Divider(
                                  height: 1,
                                  indent: 72,
                                  color: StoklyTheme.border,
                                ),
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                  leading: const StoklyIconBadge(
                                    icon: Icons.lock_outline,
                                    color: StoklyTheme.capitalColor,
                                    background: StoklyTheme.capitalBg,
                                  ),
                                  title: const Text(
                                    'Kunci sekarang',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: StoklyTheme.ink,
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right,
                                    color: StoklyTheme.muted,
                                  ),
                                  onTap: () {
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    widget.lock.lock();
                                  },
                                ),
                                const Divider(
                                  height: 1,
                                  indent: 72,
                                  color: StoklyTheme.border,
                                ),
                                ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                  leading: const StoklyIconBadge(
                                    icon: Icons.lock_open,
                                    color: StoklyTheme.expenseColor,
                                    background: StoklyTheme.expenseBg,
                                  ),
                                  title: const Text(
                                    'Nonaktifkan PIN',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: StoklyTheme.expenseColor,
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right,
                                    color: StoklyTheme.muted,
                                  ),
                                  onTap: () => _settings(remove: true),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                const Text(
                  'Data & cadangan',
                  style: TextStyle(
                    color: StoklyTheme.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      FutureBuilder<int>(
                        future: _archivedCount,
                        builder: (context, snapshot) {
                          final count = snapshot.data ?? 0;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            leading: const StoklyIconBadge(
                              icon: Icons.archive_outlined,
                              color: StoklyTheme.stockColor,
                              background: StoklyTheme.stockBg,
                            ),
                            title: const Text(
                              'Barang diarsipkan',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: StoklyTheme.ink,
                              ),
                            ),
                            subtitle: Text(
                              count > 0
                                  ? '$count barang diarsipkan'
                                  : 'Lihat dan pulihkan barang yang sudah habis',
                              style: const TextStyle(
                                color: StoklyTheme.muted,
                                fontSize: 13,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (count > 0) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: StoklyTheme.stockBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '$count',
                                      style: const TextStyle(
                                        color: StoklyTheme.forest,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                const Icon(
                                  Icons.chevron_right,
                                  color: StoklyTheme.muted,
                                ),
                              ],
                            ),
                            onTap: _saving ? null : _openArchived,
                          );
                        },
                      ),
                      const Divider(
                        height: 1,
                        indent: 72,
                        color: StoklyTheme.border,
                      ),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        leading: const StoklyIconBadge(
                          icon: Icons.file_download_outlined,
                          color: StoklyTheme.forest,
                          background: StoklyTheme.stockBg,
                        ),
                        title: const Text(
                          'Ekspor data',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: StoklyTheme.ink,
                          ),
                        ),
                        subtitle: const Text(
                          'Simpan atau salin cadangan data toko',
                          style: TextStyle(
                            color: StoklyTheme.muted,
                            fontSize: 13,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: StoklyTheme.muted,
                        ),
                        onTap: _saving ? null : _export,
                      ),
                      const Divider(
                        height: 1,
                        indent: 72,
                        color: StoklyTheme.border,
                      ),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        leading: const StoklyIconBadge(
                          icon: Icons.file_upload_outlined,
                          color: StoklyTheme.capitalColor,
                          background: StoklyTheme.capitalBg,
                        ),
                        title: const Text(
                          'Impor data',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: StoklyTheme.ink,
                          ),
                        ),
                        subtitle: const Text(
                          'Pulihkan data dari file atau teks JSON',
                          style: TextStyle(
                            color: StoklyTheme.muted,
                            fontSize: 13,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: StoklyTheme.muted,
                        ),
                        onTap: _saving ? null : _import,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Zona berbahaya',
                  style: TextStyle(
                    color: StoklyTheme.expenseColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(StoklyTheme.radiusMd),
                    side: BorderSide(
                      color: StoklyTheme.expenseColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    leading: const StoklyIconBadge(
                      icon: Icons.delete_forever_outlined,
                      color: StoklyTheme.expenseColor,
                      background: StoklyTheme.expenseBg,
                    ),
                    title: const Text(
                      'Reset semua data',
                      style: TextStyle(
                        color: StoklyTheme.expenseColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: const Text('Hapus data toko dari perangkat ini'),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: StoklyTheme.expenseColor,
                    ),
                    onTap: _saving ? null : _reset,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResetDialog extends StatefulWidget {
  const _ResetDialog({required this.storage, required this.lock});

  final StoklyStorage storage;
  final AppLock lock;

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  final _pin = TextEditingController();
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    final lock = widget.lock;
    try {
      if (lock.enabled) {
        final pin = _pin.text;
        final error = AppLock.pinPattern.hasMatch(pin)
            ? await lock.check(pin)
            : 'Masukkan 6 digit PIN.';
        if (error != null) {
          if (mounted) setState(() => _error = error);
          return;
        }
      }
      await widget.storage.resetAllData();
      var pinCleared = true;
      if (lock.enabled) {
        try {
          await lock.removePin();
        } catch (_) {
          pinCleared = false;
        }
      }
      if (mounted) Navigator.pop(context, pinCleared);
    } catch (_) {
      if (mounted) setState(() => _error = 'Reset gagal. Coba lagi.');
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
        title: const Text('Reset semua data?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Profil toko, barang, modal, penjualan, pengeluaran, dan PIN akan dihapus dari perangkat ini. Penghapusan tidak dapat dibatalkan.',
            ),
            if (widget.lock.enabled) ...[
              const SizedBox(height: 16),
              PinField(controller: _pin, label: 'PIN saat ini'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
            onPressed: _working ? null : _confirm,
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: Text(_working ? 'Menghapus…' : 'Hapus semua data'),
          ),
        ],
      ),
    );
  }
}

class _PinSettings extends StatefulWidget {
  const _PinSettings({required this.lock, required this.remove});

  final AppLock lock;
  final bool remove;

  @override
  State<_PinSettings> createState() => _PinSettingsState();
}

class _PinSettingsState extends State<_PinSettings> {
  final _current = TextEditingController();
  final _newPin = TextEditingController();
  final _confirmation = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _newPin.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final lock = widget.lock;
    final remove = widget.remove;
    final current = _current.text;
    final newPin = _newPin.text;
    if (lock.enabled && !AppLock.pinPattern.hasMatch(current)) {
      setState(() => _error = 'Masukkan 6 digit PIN saat ini.');
      return;
    }
    if (!remove &&
        (!AppLock.pinPattern.hasMatch(newPin) ||
            newPin != _confirmation.text)) {
      setState(
        () => _error = 'Masukkan PIN baru 6 digit dan ulangi dengan benar.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final error = lock.enabled ? await lock.check(current) : null;
      if (!mounted) return;
      if (error != null) {
        setState(() => _error = error);
        return;
      }
      if (remove) {
        await lock.removePin();
      } else {
        await lock.setPin(newPin);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Pengaturan PIN gagal disimpan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.lock.enabled;
    return AlertDialog(
      constraints: StoklyTheme.formDialogConstraints,
      insetPadding: StoklyTheme.formDialogInset,
      contentPadding: StoklyTheme.formDialogContent,
      scrollable: true,
      title: Row(
        children: [
          StoklyIconBadge(
            icon: widget.remove ? Icons.lock_open : Icons.shield_outlined,
            color: widget.remove
                ? StoklyTheme.expenseColor
                : StoklyTheme.forest,
            background: widget.remove
                ? StoklyTheme.expenseBg
                : StoklyTheme.stockBg,
            size: 38,
            iconSize: 19,
            radius: 11,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.remove
                  ? 'Nonaktifkan PIN'
                  : (enabled ? 'Ubah PIN' : 'Aktifkan PIN'),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (enabled) PinField(controller: _current, label: 'PIN saat ini'),
          if (!widget.remove) ...[
            if (enabled) const SizedBox(height: 12),
            PinField(controller: _newPin, label: 'PIN baru'),
            const SizedBox(height: 12),
            PinField(controller: _confirmation, label: 'Ulangi PIN baru'),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(
                  color: StoklyTheme.expenseColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: widget.remove
              ? FilledButton.styleFrom(
                  backgroundColor: StoklyTheme.expenseColor,
                )
              : null,
          onPressed: _saving ? null : _save,
          child: Text(widget.remove ? 'Nonaktifkan' : 'Simpan PIN'),
        ),
      ],
    );
  }
}

class ArchivedItemsScreen extends StatefulWidget {
  const ArchivedItemsScreen({super.key, required this.storage});

  final StoklyStorage storage;

  @override
  State<ArchivedItemsScreen> createState() => _ArchivedItemsScreenState();
}

class _ArchivedItemsScreenState extends State<ArchivedItemsScreen> {
  List<Map<String, Object?>>? _items;
  bool _loadFailed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.storage.items(includeArchived: true);
      final archived = rows
          .where((row) => (row['archived'] as int? ?? 0) == 1)
          .toList();
      if (mounted) {
        setState(() {
          _items = archived;
          _loadFailed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _restore(Map<String, Object?> row) async {
    final id = row['id'] as int;
    final name = row['name'] as String;
    setState(() => _saving = true);
    try {
      await widget.storage.setItemArchived(id, false);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$name dipulihkan dari arsip.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Barang gagal dipulihkan. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final id = row['id'] as int;
    final name = row['name'] as String;
    final counts = await widget.storage.itemTransactionCounts(id);
    if (!mounted) return;
    final hasHistory = counts.salesCount > 0 || counts.purchaseCount > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            StoklyIconBadge(
              icon: Icons.delete_outline,
              color: StoklyTheme.expenseColor,
              background: StoklyTheme.expenseBg,
              size: 38,
              iconSize: 19,
              radius: 11,
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Hapus barang?')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$name akan dihapus permanen dari daftar barang.'),
            if (hasHistory) ...[
              const SizedBox(height: 10),
              Text(
                'Barang ini tercatat pada ${counts.salesCount} penjualan dan ${counts.purchaseCount} pembelian. Riwayat transaksi kas tetap tersimpan.',
                style: const TextStyle(color: StoklyTheme.muted, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: StoklyTheme.expenseColor,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      await widget.storage.deleteItem(id);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Barang gagal dihapus. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Text('Barang diarsipkan'),
        bottom: _saving
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: SafeArea(
        child: items == null
            ? (_loadFailed
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const StoklyIconBadge(
                            icon: Icons.error_outline,
                            color: StoklyTheme.expenseColor,
                            background: StoklyTheme.expenseBg,
                            size: 52,
                            iconSize: 26,
                            radius: 16,
                          ),
                          const SizedBox(height: 12),
                          const Text('Daftar arsip gagal dimuat.'),
                          TextButton(
                            onPressed: () {
                              setState(() => _loadFailed = false);
                              _load();
                            },
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: items.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StoklyIconBadge(
                                icon: Icons.archive_outlined,
                                color: StoklyTheme.stockColor,
                                background: StoklyTheme.stockBg,
                                size: 64,
                                iconSize: 30,
                                radius: 20,
                              ),
                              SizedBox(height: 14),
                              Text(
                                'Tidak ada barang diarsipkan',
                                style: TextStyle(
                                  color: StoklyTheme.ink,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Barang yang stoknya habis dapat diarsipkan dari halaman Barang.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: StoklyTheme.muted,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final row = items[index];
                            final name = row['name'] as String;
                            final costPrice = row['cost_price'] as int?;
                            final salePrice = row['sale_price'] as int?;
                            final photo = row['photo'] as Uint8List?;
                            final details = [
                              'Modal: ${costPrice == null ? '—' : rupiah(BigInt.from(costPrice))}',
                              'Jual: ${salePrice == null ? '—' : rupiah(BigInt.from(salePrice))}',
                            ].join(' · ');

                            return Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  StoklyTheme.radiusMd,
                                ),
                                side: const BorderSide(
                                  color: StoklyTheme.border,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    if (photo != null)
                                      StockPhotoThumbnail(
                                        photo: photo,
                                        size: 42,
                                      )
                                    else
                                      const StoklyIconBadge(
                                        icon: Icons.inventory_2_outlined,
                                        color: StoklyTheme.stockColor,
                                        background: StoklyTheme.stockBg,
                                      ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: StoklyTheme.ink,
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            details,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: StoklyTheme.muted,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Pulihkan $name',
                                      onPressed: _saving
                                          ? null
                                          : () => _restore(row),
                                      icon: const Icon(
                                        Icons.unarchive_outlined,
                                        color: StoklyTheme.forest,
                                        size: 20,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Hapus $name',
                                      onPressed: _saving
                                          ? null
                                          : () => _delete(row),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: StoklyTheme.muted,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
      ),
    );
  }
}
