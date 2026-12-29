import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'theme.dart';

class AppLock extends ChangeNotifier {
  static const _key = 'stokly.app-pin.v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static final pinPattern = RegExp(r'^[0-9]{6}$');
  static int _externalActivityDepth = 0;

  /// Whether an in-app external activity (e.g., photo or file picker) is open.
  static bool get isExternalActivityActive => _externalActivityDepth > 0;

  /// Runs [action] without triggering lifecycle auto-lock while an OS picker is open.
  static Future<T> runExternalActivity<T>(Future<T> Function() action) async {
    _externalActivityDepth++;
    try {
      return await action();
    } finally {
      _externalActivityDepth--;
    }
  }

  Map<String, dynamic>? _record;
  bool ready = false;
  bool failed = false;
  bool locked = false;
  bool _disposed = false;
  int _lockGeneration = 0;

  bool get enabled => _record != null;

  void _refresh() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    failed = false;
    _refresh();
    try {
      final saved = await _storage.read(key: _key);
      if (saved != null) {
        final record = jsonDecode(saved) as Map<String, dynamic>;
        if (record['salt'] is! String || record['digest'] is! String) {
          throw const FormatException('Invalid PIN record');
        }
        _record = record;
      }
      locked = enabled;
      ready = true;
    } catch (_) {
      failed = true;
    }
    _refresh();
  }

  static String _digest(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<void> _write(Map<String, dynamic> record) async {
    await _storage.write(key: _key, value: jsonEncode(record));
    _record = record;
  }

  Future<String?> check(String pin) async {
    final record = _record;
    if (record == null) return 'PIN belum diaktifkan.';
    final until = record['retryAfter'] as int? ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (until > now) {
      return 'Coba lagi dalam ${((until - now) / 1000).ceil()} detik.';
    }
    if (_digest(record['salt'] as String, pin) != record['digest']) {
      final failures = (record['failures'] as int? ?? 0) + 1;
      await _write({
        ...record,
        'failures': failures >= 5 ? 0 : failures,
        'retryAfter': failures >= 5 ? now + 30000 : 0,
      });
      return failures >= 5
          ? 'Terlalu banyak percobaan. Coba lagi dalam 30 detik.'
          : 'PIN salah.';
    }
    if (record.containsKey('failures')) {
      await _write({'salt': record['salt'], 'digest': record['digest']});
    }
    return null;
  }

  Future<void> setPin(String pin) async {
    final random = Random.secure();
    final salt = base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
    await _write({'salt': salt, 'digest': _digest(salt, pin)});
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.paused) {
      lock();
    }
    _refresh();
  }

  Future<void> removePin() async {
    await _storage.delete(key: _key);
    _record = null;
    locked = false;
    _refresh();
  }

  void lock() {
    if (!enabled) return;
    _lockGeneration++;
    if (locked) return;
    locked = true;
    _refresh();
  }

  Future<String?> unlock(String pin) async {
    final generation = _lockGeneration;
    final error = await check(pin);
    if (generation != _lockGeneration) return 'Aplikasi terkunci kembali.';
    if (error == null) {
      locked = false;
      _refresh();
    }
    return error;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.lock, required this.child});

  final AppLock lock;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (AppLock.isExternalActivityActive) {
      if (_covered) setState(() => _covered = false);
      return;
    }
    final covered = state != AppLifecycleState.resumed && widget.lock.enabled;
    if (covered != _covered) setState(() => _covered = covered);
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      FocusManager.instance.primaryFocus?.unfocus();
      widget.lock.lock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.lock,
      builder: (context, _) {
        final lock = widget.lock;
        final hidden = _covered || !lock.ready || lock.locked;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: hidden,
              child: ExcludeFocus(
                excluding: hidden,
                child: TickerMode(enabled: !hidden, child: widget.child),
              ),
            ),
            if (_covered)
              const Scaffold()
            else if (lock.failed)
              Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: lock.load,
                    child: const Text('Pengaturan PIN gagal dimuat. Coba lagi'),
                  ),
                ),
              )
            else if (!lock.ready)
              const Scaffold(body: Center(child: CircularProgressIndicator()))
            else if (lock.locked)
              HeroControllerScope.none(
                child: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => PinUnlockScreen(lock: lock),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class PinUnlockScreen extends StatefulWidget {
  const PinUnlockScreen({super.key, required this.lock});

  final AppLock lock;

  @override
  State<PinUnlockScreen> createState() => _PinUnlockScreenState();
}

class _PinUnlockScreenState extends State<PinUnlockScreen> {
  final _pin = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_checking) return;
    if (!AppLock.pinPattern.hasMatch(_pin.text)) {
      setState(() => _error = 'Masukkan 6 digit PIN.');
      return;
    }
    setState(() => _checking = true);
    String? message;
    try {
      message = await widget.lock.unlock(_pin.text);
    } catch (_) {
      message = 'PIN gagal diperiksa. Coba lagi.';
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _error = message;
      _pin.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: StoklyTheme.background,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
            children: [
              const Center(
                child: StoklyIconBadge(
                  icon: Icons.lock_outline_rounded,
                  color: StoklyTheme.forest,
                  background: StoklyTheme.stockBg,
                  size: 72,
                  iconSize: 34,
                  radius: 24,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Stokly terkunci',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: StoklyTheme.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Masukkan 6 digit PIN untuk melanjutkan',
                textAlign: TextAlign.center,
                style: TextStyle(color: StoklyTheme.muted, fontSize: 14),
              ),
              const SizedBox(height: 24),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(StoklyTheme.radiusXl),
                  side: const BorderSide(color: StoklyTheme.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PinField(
                        controller: _pin,
                        label: 'PIN',
                        error: _error,
                        onSubmitted: _unlock,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _checking ? null : _unlock,
                        child: Text(_checking ? 'Memeriksa…' : 'Buka kunci'),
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
  );
}

class PinField extends StatelessWidget {
  const PinField({
    super.key,
    required this.controller,
    required this.label,
    this.error,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: true,
    enableInteractiveSelection: false,
    enableSuggestions: false,
    autocorrect: false,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(6),
    ],
    decoration: StoklyTheme.fieldDecoration(
      label: label,
      icon: Icons.pin_outlined,
    ).copyWith(errorText: error),
    onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
  );
}
