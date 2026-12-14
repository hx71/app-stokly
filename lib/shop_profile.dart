import 'package:flutter/material.dart';

import 'app_lock.dart';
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
  });

  final ShopProfile profile;
  final StoklyStorage storage;
  final AppLock lock;
  final ValueChanged<ShopProfile> onSaved;
  final VoidCallback onReset;

  @override
  State<ShopProfileScreen> createState() => _ShopProfileScreenState();
}

class _ShopProfileScreenState extends State<ShopProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late final _category = TextEditingController(text: widget.profile.category);
  bool _saving = false;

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
      appBar: AppBar(title: const Text('Profil')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 544),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                const SizedBox(height: 22),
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
                const SizedBox(height: 22),
                Card(
                  child: ListTile(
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
              'Profil toko, barang, modal, pemasukan, pengeluaran, dan PIN akan dihapus dari perangkat ini. Penghapusan tidak dapat dibatalkan.',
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
