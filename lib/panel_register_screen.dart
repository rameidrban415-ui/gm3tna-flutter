import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'main.dart' show kHttpBase;
import 'rooh_text.dart';
import 'i18n.dart';

/* ═══════════════════════════════════════════════════════════════
 * إنشاء حساب لوحة — شاشة كاملة فخمة (أسود + ذهبي)
 *
 * المستخدم: «ومال انشاء حساب اريد فدشي خرافي».
 * بدل النافذة الصغيرة: شاشة كاملة بخلفية سودة متدرجة، توهج ذهبي يتنفس،
 * ذرات ذهب تطفو، شعار تاج بحلقة ذهبية تدور، حقول زجاجية، فحص مباشر لكل
 * حقل، مقياس قوة الرمز، وشاشة نجاح برقم اللوحة الكبير مع زر نسخ.
 * ترجع اسم المستخدم (إذا انشأ الحساب) حتى ينكتب بشاشة الدخول.
 * ═══════════════════════════════════════════════════════════════ */

const kLuxeBlack = Color(0xFF07080B);
const kLuxeCoal = Color(0xFF12141B);
const kLuxeCard = Color(0xFF171A22);
const kLuxeGold = Color(0xFFD4AF37);
const kLuxeGoldLight = Color(0xFFF5DE8E);
const kLuxeGoldDeep = Color(0xFF9C7A1C);
const kLuxeText = Color(0xFFF4F1E8);
const kLuxeMute = Color(0xFFA9A390);

const LinearGradient kLuxeGoldGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [kLuxeGoldLight, kLuxeGold, kLuxeGoldDeep],
  stops: [0, 0.45, 1],
);

class PanelRegisterScreen extends StatefulWidget {
  const PanelRegisterScreen({super.key, this.initialUser = ''});

  final String initialUser;

  @override
  State<PanelRegisterScreen> createState() => _PanelRegisterScreenState();
}

class _PanelRegisterScreenState extends State<PanelRegisterScreen>
    with TickerProviderStateMixin {
  late final TextEditingController _user = TextEditingController(
    text: widget.initialUser,
  );
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();

  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat();
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  bool _showPass = false;
  bool _busy = false;
  bool _tried = false;
  String? _error;
  int? _panelId;
  String _createdUser = '';

  @override
  void initState() {
    super.initState();
    for (final c in [_user, _email, _phone, _pass, _confirm]) {
      c.addListener(_onEdit);
    }
  }

  void _onEdit() {
    if (!mounted) return;
    setState(() {
      if (_error != null) _error = null;
    });
  }

  @override
  void dispose() {
    _ambient.dispose();
    _enter.dispose();
    _user.dispose();
    _email.dispose();
    _phone.dispose();
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /* ── فحص الحقول (نفس شروط السيرفر) ── */
  bool get _userOk {
    final v = _user.text.trim();
    return v.length >= 3 && v.length <= 32;
  }

  bool get _emailOk {
    final v = _email.text.trim();
    return v.length <= 254 &&
        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v);
  }

  bool get _phoneOk {
    final v = _phone.text.replaceAll(RegExp(r'[\s().-]'), '');
    return RegExp(r'^\+?[0-9٠-٩۰-۹]{7,15}$').hasMatch(v);
  }

  bool get _passOk => _pass.text.length >= 8 && _pass.text.length <= 128;
  bool get _confirmOk => _confirm.text.isNotEmpty && _confirm.text == _pass.text;
  bool get _allOk => _userOk && _emailOk && _phoneOk && _passOk && _confirmOk;

  /// قوة الرمز 0..4
  int get _strength {
    final p = _pass.text;
    if (p.isEmpty) return 0;
    var score = 0;
    if (p.length >= 8) score++;
    if (p.length >= 12) score++;
    if (RegExp(r'[0-9٠-٩]').hasMatch(p) && RegExp(r'[^\d٠-٩]').hasMatch(p)) {
      score++;
    }
    if (RegExp(r'[^A-Za-z0-9؀-ۿ\s]').hasMatch(p) ||
        (RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p))) {
      score++;
    }
    return math.min(4, math.max(1, score));
  }

  static const _strengthLabels = ['', 'ضعيف', 'متوسط', 'قوي', 'ممتاز'];
  static const _strengthColors = [
    Colors.transparent,
    Color(0xFFE5484D),
    Color(0xFFF5A524),
    Color(0xFF8BD06B),
    kLuxeGold,
  ];

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _tried = true);
    if (!_allOk) {
      setState(() => _error = 'كمّل الحقول المعلّمة قبل الإنشاء');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await http
          .post(
            Uri.parse('$kHttpBase/api/panel/register'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user': _user.text.trim(),
              'email': _email.text.trim(),
              'phone': _phone.text.trim(),
              'pass': _pass.text,
              'confirmPass': _confirm.text,
            }),
          )
          .timeout(const Duration(seconds: 20));
      Map<String, dynamic> result = const {};
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) result = decoded;
      } catch (_) {}
      if (!mounted) return;
      if (response.statusCode != 201 || result['ok'] != true) {
        setState(() {
          _busy = false;
          _error = (result['message'] ?? result['error'] ?? 'تعذر إنشاء الحساب')
              .toString();
        });
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() {
        _busy = false;
        _createdUser = _user.text.trim();
        _panelId = (result['panelId'] as num?)?.toInt() ?? 0;
      });
      _enter
        ..reset()
        ..forward();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر الاتصال بالخادم — تأكد من الإنترنت وحاول مرة ثانية';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: kLuxeBlack,
          body: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _ambient,
                    builder: (_, _) => CustomPaint(
                      painter: _LuxeBackdropPainter(_ambient.value),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'رجوع',
                            onPressed: () => Navigator.of(context).pop(
                              _panelId != null ? _createdUser : null,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.06,
                              ),
                              foregroundColor: kLuxeGoldLight,
                            ),
                            icon: const Icon(Icons.arrow_forward_rounded),
                          ),
                          const Spacer(),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: FadeTransition(
                              opacity: CurvedAnimation(
                                parent: _enter,
                                curve: Curves.easeOut,
                              ),
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.04),
                                  end: Offset.zero,
                                ).animate(
                                  CurvedAnimation(
                                    parent: _enter,
                                    curve: Curves.easeOutCubic,
                                  ),
                                ),
                                child: _panelId == null
                                    ? _formView()
                                    : _successView(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /* ── الشعار: تاج داخل حلقة ذهبية تدور ── */
  Widget _emblem({IconData icon = Icons.workspace_premium_rounded}) {
    return SizedBox(
      width: 112,
      height: 112,
      child: AnimatedBuilder(
        animation: _ambient,
        builder: (_, child) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: kLuxeGold.withValues(
                      alpha: 0.22 +
                          0.12 * math.sin(_ambient.value * 2 * math.pi),
                    ),
                    blurRadius: 42,
                    spreadRadius: 4,
                  ),
                ],
              ),
            ),
            Transform.rotate(
              angle: _ambient.value * 2 * math.pi,
              child: Container(
                width: 104,
                height: 104,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      kLuxeGoldDeep,
                      kLuxeGoldLight,
                      kLuxeGold,
                      Color(0xFF5E4A12),
                      kLuxeGoldDeep,
                    ],
                  ),
                ),
              ),
            ),
            child!,
          ],
        ),
        child: Container(
          width: 94,
          height: 94,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [Color(0xFF232634), kLuxeBlack],
            ),
          ),
          child: ShaderMask(
            shaderCallback: (rect) => kLuxeGoldGradient.createShader(rect),
            child: Icon(icon, size: 50, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _goldTitle(String text, {double size = 26}) => ShaderMask(
    shaderCallback: (rect) => kLuxeGoldGradient.createShader(rect),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w900,
        color: Colors.white,
        letterSpacing: 0.2,
        height: 1.25,
      ),
    ),
  );

  Widget _glassCard({required Widget child}) => Container(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          kLuxeCard.withValues(alpha: 0.94),
          kLuxeCoal.withValues(alpha: 0.96),
        ],
      ),
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: kLuxeGold.withValues(alpha: 0.32)),
      boxShadow: const [
        BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 18)),
      ],
    ),
    child: child,
  );

  Widget _formView() {
    final strength = _strength;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: _emblem()),
        const SizedBox(height: 16),
        _goldTitle('إنشاء حساب لوحة'),
        const SizedBox(height: 6),
        const Text(
          'لوحتك الخاصة لإدارة غرفتك — بخطوة وحدة',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: kLuxeMute, height: 1.4),
        ),
        const SizedBox(height: 16),
        _stepsStrip(),
        const SizedBox(height: 16),
        _glassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _luxeField(
                controller: _user,
                label: 'اسم المستخدم',
                hint: 'من 3 إلى 32 حرف',
                icon: Icons.person_rounded,
                ok: _userOk,
                error: 'الاسم من 3 إلى 32 حرفاً',
                action: TextInputAction.next,
              ),
              _luxeField(
                controller: _email,
                label: 'البريد الإلكتروني',
                hint: 'name@example.com',
                icon: Icons.alternate_email_rounded,
                ok: _emailOk,
                error: 'اكتب بريداً إلكترونياً صحيحاً',
                keyboard: TextInputType.emailAddress,
                action: TextInputAction.next,
                ltr: true,
              ),
              _luxeField(
                controller: _phone,
                label: 'رقم الهاتف',
                hint: '+9647XXXXXXXXX',
                icon: Icons.phone_iphone_rounded,
                ok: _phoneOk,
                error: 'اكتب رقم هاتف صحيح مع رمز الدولة عند الحاجة',
                keyboard: TextInputType.phone,
                action: TextInputAction.next,
                ltr: true,
              ),
              _luxeField(
                controller: _pass,
                label: 'رمز الدخول',
                hint: '8 أحرف على الأقل',
                icon: Icons.lock_rounded,
                ok: _passOk,
                error: 'الرمز من 8 إلى 128 حرفاً',
                obscure: !_showPass,
                action: TextInputAction.next,
                trailing: IconButton(
                  tooltip: _showPass ? 'إخفاء الرمز' : 'إظهار الرمز',
                  onPressed: () => setState(() => _showPass = !_showPass),
                  icon: Icon(
                    _showPass
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    color: kLuxeMute,
                    size: 20,
                  ),
                ),
                bottomGap: 6,
              ),
              _strengthMeter(strength),
              const SizedBox(height: 12),
              _luxeField(
                controller: _confirm,
                label: 'أعد كتابة الرمز',
                icon: Icons.lock_reset_rounded,
                ok: _confirmOk,
                error: 'الرمزان غير متطابقين',
                obscure: !_showPass,
                action: TextInputAction.done,
                onSubmitted: (_) => _submit(),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _error == null
                    ? const SizedBox.shrink()
                    : Container(
                        key: ValueKey(_error),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5484D).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFE5484D).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Color(0xFFFF8A8E),
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: Color(0xFFFFC2C4),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              _goldButton(
                label: 'إنشاء الحساب',
                icon: Icons.auto_awesome_rounded,
                onTap: _busy ? null : _submit,
                busy: _busy,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shield_rounded, size: 16, color: kLuxeMute),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'بياناتك محفوظة على سيرفرنا فقط ولا تُشارك مع أحد',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: kLuxeMute),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stepsStrip() {
    Widget step(String n, String label, bool on) => Expanded(
      child: Column(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: on ? kLuxeGoldGradient : null,
              color: on ? null : Colors.white.withValues(alpha: 0.06),
              border: Border.all(
                color: kLuxeGold.withValues(alpha: on ? 0 : 0.35),
              ),
            ),
            child: Text(
              n,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: on ? kLuxeBlack : kLuxeGoldLight,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: on ? kLuxeText : kLuxeMute,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
    Widget line() => Container(
      width: 24,
      height: 1.4,
      margin: const EdgeInsets.only(bottom: 22),
      color: kLuxeGold.withValues(alpha: 0.35),
    );
    final done = _panelId != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        step('١', 'سجّل حسابك', true),
        line(),
        step('٢', 'أرسل رقم اللوحة للدعم', done),
        line(),
        step('٣', 'ادخل وأدر غرفتك', false),
      ],
    );
  }

  Widget _luxeField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool ok,
    required String error,
    String? hint,
    bool obscure = false,
    TextInputType? keyboard,
    TextInputAction? action,
    bool ltr = false,
    Widget? trailing,
    double bottomGap = 12,
    ValueChanged<String>? onSubmitted,
  }) {
    // الخطأ يطلع بعد أول محاولة إنشاء، وتطابق الرمز يتفحص أول ما يكمل.
    final showError = !ok &&
        (_tried ||
            (identical(controller, _confirm) &&
                _confirm.text.length >= _pass.text.length &&
                _confirm.text.isNotEmpty));
    final tone = ok
        ? kLuxeGold
        : showError
        ? const Color(0xFFE5484D)
        : Colors.white.withValues(alpha: 0.12);
    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboard,
            textInputAction: action,
            onSubmitted: onSubmitted,
            autocorrect: false,
            enableSuggestions: !obscure,
            textDirection: ltr ? TextDirection.ltr : null,
            cursorColor: kLuxeGold,
            style: const TextStyle(
              fontSize: 15.5,
              color: kLuxeText,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              hintTextDirection: ltr ? TextDirection.ltr : null,
              labelStyle: const TextStyle(color: kLuxeMute, fontSize: 14.5),
              floatingLabelStyle: const TextStyle(
                color: kLuxeGoldLight,
                fontWeight: FontWeight.w800,
              ),
              hintStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.28),
                fontSize: 14,
              ),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.04),
              prefixIcon: Icon(
                icon,
                size: 20,
                color: ok ? kLuxeGold : kLuxeMute,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ?trailing,
                  AnimatedScale(
                    scale: ok ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: const Padding(
                      padding: EdgeInsetsDirectional.only(end: 10),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: kLuxeGold,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: tone, width: ok ? 1.2 : 1),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: kLuxeGold, width: 1.7),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: showError
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 8,
                      top: 5,
                    ),
                    child: Text(
                      error,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFFFF8A8E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _strengthMeter(int strength) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: _pass.text.isEmpty ? 0.45 : 1,
      child: Row(
        children: [
          for (var i = 1; i <= 4; i++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: i <= strength
                      ? _strengthColors[strength]
                      : Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            if (i < 4) const SizedBox(width: 5),
          ],
          const SizedBox(width: 10),
          SizedBox(
            width: 52,
            child: Text(
              strength == 0 ? 'القوة' : _strengthLabels[strength],
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: strength == 0 ? kLuxeMute : _strengthColors[strength],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _goldButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    bool busy = false,
  }) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: onTap == null && !busy ? 0.55 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: kLuxeGoldGradient,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: kLuxeGold.withValues(alpha: 0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(
              height: 56,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: kLuxeBlack,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: kLuxeBlack, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: kLuxeBlack,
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

  Widget _successView() {
    final id = _panelId ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ScaleTransition(
            scale: CurvedAnimation(parent: _enter, curve: Curves.elasticOut),
            child: _emblem(icon: Icons.verified_rounded),
          ),
        ),
        const SizedBox(height: 18),
        _goldTitle('مبروك! لوحتك جاهزة', size: 27),
        const SizedBox(height: 6),
        Text(
          'أهلاً $_createdUser',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            color: kLuxeText,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        _stepsStrip(),
        const SizedBox(height: 18),
        _glassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'رقم لوحتك',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: kLuxeMute,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: Colors.black.withValues(alpha: 0.35),
                  border: Border.all(color: kLuxeGold.withValues(alpha: 0.5)),
                ),
                child: _goldTitle('$id', size: 44),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: '$id'));
                  HapticFeedback.selectionClick();
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: kLuxeCard,
                        content: Text(
                          'انسخ رقم اللوحة',
                          style: TextStyle(color: kLuxeGoldLight),
                        ),
                      ),
                    );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: kLuxeGoldLight,
                  side: BorderSide(color: kLuxeGold.withValues(alpha: 0.6)),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('نسخ الرقم'),
              ),
              const SizedBox(height: 14),
              const Text(
                'أرسل هذا الرقم للدعم الفني حتى يربط لوحتك بغرفة، وبعدها ادخل باسم المستخدم والرمز اللي اخترتهم. لا تشارك رمز الدخول مع أحد.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.6, color: kLuxeText),
              ),
              const SizedBox(height: 16),
              _goldButton(
                label: 'الذهاب لتسجيل الدخول',
                icon: Icons.login_rounded,
                onTap: () => Navigator.of(context).pop(_createdUser),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// خلفية سودة متدرجة + توهج ذهبي يتنفس + ذرات ذهب تطفو ببطء.
class _LuxeBackdropPainter extends CustomPainter {
  _LuxeBackdropPainter(this.t);

  final double t;

  static final List<_Mote> _motes = List.generate(26, (i) {
    final r = math.Random(i * 7919 + 17);
    return _Mote(
      x: r.nextDouble(),
      y: r.nextDouble(),
      size: 0.8 + r.nextDouble() * 2.2,
      speed: 0.25 + r.nextDouble() * 0.75,
      phase: r.nextDouble(),
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B0C11), kLuxeBlack, Color(0xFF120F07)],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );
    final pulse = 0.5 + 0.5 * math.sin(t * 2 * math.pi);
    final glowCenter = Offset(size.width / 2, size.height * 0.2);
    final glowRadius = math.max(size.width, 320.0) * (0.62 + 0.06 * pulse);
    canvas.drawCircle(
      glowCenter,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            kLuxeGold.withValues(alpha: 0.16 + 0.06 * pulse),
            kLuxeGold.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius)),
    );
    final cornerCenter = Offset(size.width * 0.1, size.height * 0.98);
    final cornerRadius = size.width * 0.7;
    canvas.drawCircle(
      cornerCenter,
      cornerRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF8C6A12).withValues(alpha: 0.14),
            const Color(0xFF8C6A12).withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(center: cornerCenter, radius: cornerRadius),
        ),
    );
    final dot = Paint();
    for (final m in _motes) {
      final progress = (m.phase + t * m.speed) % 1.0;
      final y = (m.y - progress) % 1.0;
      final x = m.x + 0.015 * math.sin((progress + m.phase) * 2 * math.pi);
      final twinkle = 0.35 + 0.65 * (0.5 + 0.5 * math.sin((t * 3 + m.phase) * 2 * math.pi));
      dot.color = kLuxeGoldLight.withValues(alpha: 0.10 + 0.32 * twinkle);
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        m.size,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(_LuxeBackdropPainter old) => old.t != t;
}

class _Mote {
  const _Mote({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.phase,
  });

  final double x;
  final double y;
  final double size;
  final double speed;
  final double phase;
}
