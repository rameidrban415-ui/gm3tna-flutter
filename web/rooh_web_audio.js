window.roohWebAudio = {timeZone() { return Intl.DateTimeFormat().resolvedOptions().timeZone || ''; }};

/* «شاشة ما تنغلق»: نسخة المتصفح بالهاتف — طول ما الصفحة ظاهرة نطلب من
 * المتصفح يخلي الشاشة شغّالة (Screen Wake Lock). المتصفح يفكّه وحده من
 * تختفي الصفحة، فنرجع نطلبه من ترجع، وبعد أول لمسة (بعض المتصفحات تطلب
 * تفاعل). المتصفحات اللي ما تدعمه ما يصير بيها شي. */
(function () {
  let lock = null;
  async function keepAwake() {
    try {
      if (!('wakeLock' in navigator) || document.visibilityState !== 'visible') return;
      if (lock && !lock.released) return;
      lock = await navigator.wakeLock.request('screen');
      lock.addEventListener('release', function () { lock = null; });
    } catch (_) { /* غير مدعوم أو مرفوض — نتجاهل */ }
  }
  document.addEventListener('visibilitychange', keepAwake);
  window.addEventListener('pointerdown', keepAwake, { passive: true });
  window.addEventListener('load', keepAwake);
})();
