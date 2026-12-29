import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backup_dialogs.dart';
import 'rupiah.dart';
import 'storage.dart';
import 'theme.dart';

class ShopSetupScreen extends StatefulWidget {
  const ShopSetupScreen({
    super.key,
    required this.storage,
    required this.onComplete,
  });

  final StoklyStorage storage;
  final ValueChanged<ShopProfile> onComplete;

  @override
  State<ShopSetupScreen> createState() => _ShopSetupScreenState();
}

class _ShopSetupScreenState extends State<ShopSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _capital = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _capital.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final profile = (name: _name.text.trim(), category: _category.text.trim());
    final rawCapital = _capital.text.trim();
    final capital = rawCapital.isEmpty ? 0 : parseRupiahInput(rawCapital)!;
    setState(() => _saving = true);
    try {
      await widget.storage.createShop(profile, capital);
      if (mounted) widget.onComplete(profile);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Toko gagal disimpan. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _importBackup() async {
    if (_saving) return;
    final profile = await showImportBackupDialog(context, widget.storage);
    if (mounted && profile != null) {
      widget.onComplete(profile);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelLarge?.copyWith(
      color: StoklyTheme.ink,
      fontWeight: FontWeight.w700,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: StoklyTheme.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: _form,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 28),
                  children: [
                    _header(theme),
                    const SizedBox(height: 16),
                    Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          StoklyTheme.radiusXl,
                        ),
                        side: const BorderSide(color: StoklyTheme.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Nama toko', style: labelStyle),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _name,
                              enabled: !_saving,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: StoklyTheme.fieldDecoration(
                                hint: 'Contoh: Toko Melati',
                                icon: Icons.storefront_outlined,
                              ),
                              validator: (value) => value!.trim().isEmpty
                                  ? 'Masukkan nama toko.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            Text('Kategori toko', style: labelStyle),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _category,
                              enabled: !_saving,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: TextInputAction.next,
                              decoration: StoklyTheme.fieldDecoration(
                                hint: 'Contoh: Sembako',
                                icon: Icons.category_outlined,
                              ),
                              validator: (value) => value!.trim().isEmpty
                                  ? 'Masukkan kategori toko.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            Text('Modal awal', style: labelStyle),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _capital,
                              inputFormatters: const [RupiahInputFormatter()],
                              enabled: !_saving,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _save(),
                              decoration:
                                  StoklyTheme.fieldDecoration(
                                    hint: '0',
                                  ).copyWith(
                                    prefixIcon: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      child: Text(
                                        'Rp',
                                        style: TextStyle(
                                          color: StoklyTheme.forest,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 48,
                                    ),
                                  ),
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                if (text.isEmpty) return null;
                                if (parseRupiahInput(text) == null) {
                                  return 'Masukkan nominal rupiah yang valid.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.info_outline,
                                  size: 15,
                                  color: StoklyTheme.muted,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Isi 0 jika modal sudah tercatat atau belum ada.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: StoklyTheme.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            FilledButton(
                              onPressed: _saving ? null : _save,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      _saving
                                          ? 'Menyimpan…'
                                          : 'Simpan dan mulai',
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  if (_saving)
                                    const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 20,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _importBackup,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                side: const BorderSide(
                                  color: StoklyTheme.borderStrong,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                foregroundColor: StoklyTheme.forest,
                                textStyle: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                              icon: const Icon(
                                Icons.file_upload_outlined,
                                size: 19,
                              ),
                              label: const Text('Impor dari cadangan'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) {
    return StoklyHeroCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    'assets/stokly-icon.png',
                    width: 40,
                    height: 40,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Stokly',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: StoklyTheme.mint,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Siapkan toko Anda',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Catat stok barang, modal, dan arus kas toko dengan rapi.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: StoklyTheme.mint.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}
