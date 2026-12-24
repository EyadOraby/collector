// Runs before the page is drawn. lib/platform/page_web.dart keeps both settings here.
(function () {
  var look = null;
  var language = null;
  try {
    look = localStorage.getItem('collector-look');
    language = localStorage.getItem('collector-language');
  } catch (error) {
    // No storage in this window: the device's own settings it is.
  }
  var dark =
    look === 'dark' ||
    (look !== 'light' && matchMedia('(prefers-color-scheme: dark)').matches);
  var arabic = (language || navigator.language || 'en').slice(0, 2) === 'ar';
  var root = document.documentElement;
  root.dataset.dark = dark;
  root.lang = arabic ? 'ar' : 'en';
  root.dir = arabic ? 'rtl' : 'ltr';
  if (dark) {
    document.querySelector('meta[name="theme-color"]').content = '#0a2a22';
  }
  addEventListener('flutter-first-frame', function () {
    var opening = document.getElementById('opening');
    if (opening) opening.remove();
  });
})();
