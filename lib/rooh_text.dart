import 'package:material_ui/material_ui.dart' as m;

import 'i18n.dart';

/* ═══════════════════════════════════════════════════════════════
 * Text و InputDecoration مالتنا — نفس مال Flutter بالضبط، بس تترجم.
 *
 * كل ملفات الواجهة تستورد Flutter بـ `hide Text, InputDecoration`
 * وتستورد هذا الملف. فكل `Text('…')` بالتطبيق (حتى const) يمر من هنا:
 * بالعربي يطلع مثل ما هو، وبالإنكليزي يتترجم وقت الرسم ويصير من اليسار.
 * ═══════════════════════════════════════════════════════════════ */

class Text extends m.StatelessWidget {
  const Text(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : textSpan = null;

  const Text.rich(
    m.InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : data = null;

  final String? data;
  final m.InlineSpan? textSpan;
  final m.TextStyle? style;
  final m.StrutStyle? strutStyle;
  final m.TextAlign? textAlign;
  final m.TextDirection? textDirection;
  final m.Locale? locale;
  final bool? softWrap;
  final m.TextOverflow? overflow;
  final m.TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final m.TextWidthBasis? textWidthBasis;
  final m.TextHeightBehavior? textHeightBehavior;
  final m.Color? selectionColor;

  @override
  m.Widget build(m.BuildContext context) {
    final lang = RoohLang.of(context);
    var direction = textDirection;
    if (data != null) {
      final shown = trFor(lang, data!);
      // نص صار إنكليزي: يمشي من اليسار حتى الترقيم يطلع بمكانه.
      if (shown != data &&
          (direction == m.TextDirection.rtl ||
              (direction == null &&
                  m.Directionality.maybeOf(context) ==
                      m.TextDirection.rtl))) {
        direction = m.TextDirection.ltr;
      }
      return m.Text(
        shown,
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: direction,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel == null
            ? null
            : trFor(lang, semanticsLabel!),
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      );
    }
    final span = lang == kRoohLangArabic
        ? textSpan!
        : _translateSpan(lang, textSpan!);
    return m.Text.rich(
      span,
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: direction,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    );
  }
}

m.InlineSpan _translateSpan(String lang, m.InlineSpan span) {
  if (span is! m.TextSpan || span is UntranslatedTextSpan) return span;
  final text = span.text;
  final shown = text == null ? null : trFor(lang, text);
  final children = span.children;
  List<m.InlineSpan>? mapped;
  var changed = shown != text;
  if (children != null) {
    mapped = [for (final child in children) _translateSpan(lang, child)];
    for (var i = 0; i < children.length; i++) {
      if (!identical(mapped[i], children[i])) {
        changed = true;
        break;
      }
    }
  }
  if (!changed) return span;
  return m.TextSpan(
    text: shown,
    children: mapped ?? children,
    style: span.style,
    recognizer: span.recognizer,
    mouseCursor: span.mouseCursor,
    onEnter: span.onEnter,
    onExit: span.onExit,
    semanticsLabel: span.semanticsLabel,
    locale: span.locale,
    spellOut: span.spellOut,
  );
}

/// نفس InputDecoration مال Flutter، بس العنوان والتلميح والمساعدة
/// يتترجمون لمن ينقرون (الحقول بالإنكليزي تطلع إنكليزي).
class InputDecoration extends m.InputDecoration {
  const InputDecoration({
    super.alignLabelWithHint,
    super.border,
    super.constraints,
    super.contentPadding,
    super.counterStyle,
    super.counterText,
    super.disabledBorder,
    super.enabledBorder,
    super.errorText,
    super.fillColor,
    super.filled,
    super.floatingLabelStyle,
    super.focusedBorder,
    super.helperText,
    super.hintMaxLines,
    super.hintStyle,
    super.hintText,
    super.hintTextDirection,
    super.isDense,
    super.labelStyle,
    super.labelText,
    super.prefixIcon,
    super.suffixIcon,
    super.prefixText,
    super.suffixText,
    super.errorBorder,
    super.focusedErrorBorder,
    super.prefix,
    super.suffix,
    super.icon,
    super.label,
    super.isCollapsed,
    super.enabled,
    super.floatingLabelBehavior,
    super.prefixIconConstraints,
    super.suffixIconConstraints,
    super.counter,
    super.errorStyle,
    super.errorMaxLines,
    super.helperStyle,
    super.helperMaxLines,
    super.focusColor,
    super.hoverColor,
    super.semanticCounterText,
  });

  @override
  String? get labelText => trOpt(super.labelText);

  @override
  String? get hintText => trOpt(super.hintText);

  @override
  String? get helperText => trOpt(super.helperText);

  @override
  String? get errorText => trOpt(super.errorText);

  @override
  String? get counterText {
    final value = super.counterText;
    return value == null || value.isEmpty ? value : tr(value);
  }

  @override
  String? get prefixText => trOpt(super.prefixText);

  @override
  String? get suffixText => trOpt(super.suffixText);

  @override
  m.TextDirection? get hintTextDirection {
    final dir = super.hintTextDirection;
    if (dir == m.TextDirection.rtl && roohIsEnglish) {
      return m.TextDirection.ltr;
    }
    return dir;
  }
}
