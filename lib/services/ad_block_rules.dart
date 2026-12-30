/// Domain blocklist and injected hardening scripts for WebView fallback mode.
class AdBlockRules {
  AdBlockRules._();

  /// Common ad, tracker, pop-under, and redirect network host substrings.
  static const List<String> blockedDomains = <String>[
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'googletagmanager.com',
    'google-analytics.com',
    'adservice.google.com',
    'pagead2.googlesyndication.com',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'exoclick.com',
    'juicyads.com',
    'trafficjunky.com',
    'trafficstars.com',
    'adsterra.com',
    'highperformanceformat.com',
    'effectivegatecpm.com',
    'hilltopads.com',
    'clickadu.com',
    'ad-maven.com',
    'admaven.com',
    'monetag.com',
    'tsyndicate.com',
    'realsrv.com',
    'a-ads.com',
    'revcontent.com',
    'taboola.com',
    'outbrain.com',
    'mgid.com',
    'criteo.com',
    'adnxs.com',
    'pubmatic.com',
    'rubiconproject.com',
    'openx.net',
    'amazon-adsystem.com',
    'facebook.net',
    'scorecardresearch.com',
    'quantserve.com',
    'hotjar.com',
    'onclickads.net',
    'syndication.realsrv.com',
    'go.oclasrv.com',
    'onclkds.com',
    'acscdn.com',
    'bidgear.com',
  ];

  /// Returns true only when the URL's HOST is a listed domain or a subdomain
  /// of one. Everything else (page origin, CDNs, media, players) is allowed.
  static bool isBlockedUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return blockedDomains.any((d) => host == d || host.endsWith('.$d'));
  }

  /// Content-blocker regex anchored to the host, so that a domain name found in
  /// a path or query string does not block the request. Android needs a full
  /// match, hence the trailing `.*`.
  static String urlFilterFor(String domain) {
    final escaped = domain.replaceAll('.', r'\.');
    return '^https?://([^/?#]*\\.)?$escaped[:/].*';
  }

  /// JavaScript injected after load to remove overlays/popups and show the player.
  static const String videoFocusAndAdBlockScript = r'''
(function() {
  if (window.__urlluncherHardened) return;
  window.__urlluncherHardened = true;

  // 1. Neutralize window.open popups and annoying confirm/alert traps.
  window.open = function() { return null; };
  window.alert = function() {};
  window.confirm = function() { return false; };
  window.prompt = function() { return null; };

  // 2. Hide elements whose id or class is clearly an ad. Whole words only:
  // substring matching also hid "header", "uploads" and player overlays.
  const adName = /^(ad|ads|advert|adverts|advertisement|adsbygoogle|adsbox|popunder)([-_]|$)/i;

  function cleanAds() {
    document.querySelectorAll('[id], [class]').forEach(el => {
      try {
        if (el === document.body || el === document.documentElement) return;
        if (el.matches('video, iframe') || el.querySelector('video, iframe')) return;
        const names = [el.id].concat(Array.from(el.classList));
        if (names.some(n => adName.test(n))) {
          el.style.setProperty('display', 'none', 'important');
        }
      } catch (_) {}
    });

    // Remove invisible full-screen click-jack overlays.
    document.querySelectorAll('div, a, section').forEach(el => {
      try {
        if (el.querySelector('video, iframe')) return;
        const style = window.getComputedStyle(el);
        const z = parseInt(style.zIndex || '0', 10);
        const rect = el.getBoundingClientRect();
        const isCovering = rect.width > window.innerWidth * 0.7 &&
                           rect.height > window.innerHeight * 0.7;
        const isTransparent = parseFloat(style.opacity || '1') < 0.05 ||
                              style.backgroundColor === 'rgba(0, 0, 0, 0)';
        if (style.position === 'fixed' && z > 999 && isCovering && isTransparent) {
          el.remove();
        }
      } catch (_) {}
    });
  }

  // 3. Never resize the video or lock the page. Unlock scrolling (a hidden
  // popup can leave it locked) and bring the biggest player into view once.
  function unlockScroll() {
    [document.documentElement, document.body].forEach(el => {
      if (el) el.style.setProperty('overflow', 'auto', 'important');
    });
  }

  let touched = false;
  document.addEventListener('touchstart', () => { touched = true; }, true);

  function showPlayer() {
    if (touched) return true;
    const area = el => {
      const r = el.getBoundingClientRect();
      return r.width < 200 || r.height < 100 ? 0 : r.width * r.height;
    };
    const player = Array.from(document.querySelectorAll('video, iframe'))
        .filter(el => area(el) > 0)
        .sort((a, b) => area(b) - area(a))[0];
    if (!player) return false;
    player.scrollIntoView({ block: 'center', inline: 'center' });
    return true;
  }

  // 4. Block click hijacks on non-video anchors with target=_blank.
  document.addEventListener('click', function(e) {
    const a = e.target && e.target.closest ? e.target.closest('a') : null;
    if (a && a.target === '_blank') {
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);

  cleanAds();
  unlockScroll();
  let shown = showPlayer();

  // Re-run briefly for dynamically mounted players.
  let attempts = 0;
  const timer = setInterval(() => {
    attempts++;
    cleanAds();
    unlockScroll();
    if (!shown) shown = showPlayer();
    if (attempts >= 15) clearInterval(timer);
  }, 600);
})();
''';
}
