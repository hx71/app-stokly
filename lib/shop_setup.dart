import 'package:flutter/material.dart';
import 'rupiah.dart';
import 'package:flutter/services.dart';

import 'storage.dart';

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
    final capital = parseRupiahInput(_capital.text)!;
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

  static const _forest = Color(0xFF103B34);
  static const _ink = Color(0xFF182F28);
  static const _muted = Color(0xFF52655E);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelLarge?.copyWith(
      color: _ink,
      fontWeight: FontWeight.w700,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7F3),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 524),
              child: Form(
                key: _form,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    _header(theme),
                    const SizedBox(height: 16),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFE2E9E1)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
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
                              decoration: _fieldDecoration(
                                'Contoh: Toko Melati',
                                Icons.storefront_outlined,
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
                              decoration: _fieldDecoration(
                                'Contoh: Sembako',
                                Icons.category_outlined,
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
                              decoration: _fieldDecoration('0').copyWith(
                                prefixIcon: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14),
                                  child: Text(
                                    'Rp',
                                    style: TextStyle(
                                      color: _forest,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                prefixIconConstraints: const BoxConstraints(
                                  minWidth: 48,
                                ),
                              ),
                              validator: (value) {
                                if (parseRupiahInput(value) == null) {
                                  return 'Masukkan nominal rupiah yang valid.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Isi 0 jika modal sudah tercatat atau belum ada.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: _muted,
                              ),
                            ),
                            const SizedBox(height: 22),
                            FilledButton(
                              onPressed: _saving ? null : _save,
                              style: FilledButton.styleFrom(
                                backgroundColor: _forest,
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(54),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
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
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_forest, Color(0xFF19574A)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -38,
            top: -38,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0x269AE8BA), width: 24),
                ),
                child: const SizedBox.square(dimension: 174),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/stokly-icon.png',
                        width: 42,
                        height: 42,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Stokly',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: const Color(0xFFD9F3E1),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Siapkan toko Anda',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint, [IconData? icon]) {
    final radius = BorderRadius.circular(14);
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _muted),
      prefixIcon: icon == null ? null : Icon(icon, size: 20, color: _forest),
      filled: true,
      fillColor: const Color(0xFFF5F8F4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Color(0xFFDCE6DE)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: _forest, width: 1.5),
      ),
      errorMaxLines: 2,
    );
  }
}
