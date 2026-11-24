/* Miniflux client-side visual language: DOM-only, inline, no external assets.
   Category names in the registry/API are never rewritten; only DOM labels change. */
(function () {
  'use strict';

  var MAX_CHARS = 120000;
  var re = /(\/\/[^\n]*|#[^\n]*|\/\*[\s\S]*?\*\/)|(`(?:\\.|[^`\\])*`|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|\b(0x[\da-fA-F]+|\d+(?:\.\d+)?)\b|\b(const|let|var|function|return|if|else|for|while|class|import|from|export|def|lambda|try|except|finally|with|as|in|is|not|and|or|true|false|null|none|True|False|None|sudo|apt|dnf|pacman|kubectl|docker|podman|systemctl|curl|echo|cd|ls|git|flux|miniflux)\b|\b([A-Za-z_$][\w$]*)(?=\s*\()|(^[ \t]*[A-Za-z_][\w.-]*)(?=[ \t]*[:=](?![=/]))/gm;
  var PALETTES = ['signal', 'vintage', 'neon'];
  var CATEGORIES = [
    { key: 'anime', pattern: /anime|manga/i, emoji: '🌸' },
    { key: 'politics', pattern: /politic|diplomac/i, emoji: '🏛' },
    { key: 'macro', pattern: /macro|central banks?|econom|markets?|financial/i, emoji: '📈' },
    { key: 'security', pattern: /securit|advis|vulnerab|\bcve\b/i, emoji: '🛡' },
    { key: 'tech', pattern: /tech|\bai\b|cyber/i, emoji: '💻' }
  ];

  function className(match) {
    if (match[1]) return 'tok-comment';
    if (match[2]) return 'tok-string';
    if (match[3]) return 'tok-number';
    if (match[4]) return 'tok-keyword';
    if (match[5]) return 'tok-function';
    if (match[6]) return 'tok-field';
    return '';
  }

  function highlight(node) {
    if (!node || node.dataset.minifluxSkyHighlighted === '1') return;
    var text = node.textContent || '';
    if (text.length === 0 || text.length > MAX_CHARS) return;

    var fragment = document.createDocumentFragment();
    var last = 0;
    var match;
    re.lastIndex = 0;
    while ((match = re.exec(text)) !== null) {
      if (match.index > last) {
        fragment.appendChild(document.createTextNode(text.slice(last, match.index)));
      }
      var span = document.createElement('span');
      span.className = className(match);
      span.textContent = match[0];
      fragment.appendChild(span);
      last = re.lastIndex;
    }
    if (last < text.length) {
      fragment.appendChild(document.createTextNode(text.slice(last)));
    }

    node.textContent = '';
    node.appendChild(fragment);
    node.dataset.minifluxSkyHighlighted = '1';
  }

  function applyPalette() {
    var requested = new URLSearchParams(location.search).get('sky');
    if (PALETTES.indexOf(requested) !== -1) {
      document.documentElement.dataset.skyPalette = requested;
    }
  }

  function decorate(category) {
    if (!category || category.dataset.minifluxSkyDecorated === '1') return;
    var label = (category.textContent || '').trim();
    if (label.length === 0) return;

    var found = null;
    for (var i = 0; i < CATEGORIES.length; i += 1) {
      if (CATEGORIES[i].pattern.test(label)) {
        found = CATEGORIES[i];
        break;
      }
    }
    category.dataset.minifluxSkyDecorated = '1';
    if (!found) return;

    category.dataset.skyCategory = found.key;
    var scope = category.closest('.entry-item') || category.closest('.category-item');
    if (scope) scope.dataset.skyCategory = found.key;
    var badge = document.createElement('span');
    badge.className = 'sky-category-emoji';
    badge.setAttribute('aria-hidden', 'true');
    badge.textContent = found.emoji + ' ';
    category.insertBefore(badge, category.firstChild);
  }

  function decorateCategoryItem(item) {
    if (!item || item.dataset.minifluxSkyDecorated === '1') return;
    var title = item.querySelector('.item-title');
    if (!title) return;
    var label = (title.textContent || '').trim();
    var found = null;
    for (var i = 0; i < CATEGORIES.length; i += 1) {
      if (CATEGORIES[i].pattern.test(label)) {
        found = CATEGORIES[i];
        break;
      }
    }
    item.dataset.minifluxSkyDecorated = '1';
    if (!found) return;
    item.dataset.skyCategory = found.key;
    var target = title.querySelector('a') || title;
    var badge = document.createElement('span');
    badge.className = 'sky-category-emoji';
    badge.setAttribute('aria-hidden', 'true');
    badge.textContent = found.emoji + ' ';
    target.insertBefore(badge, target.firstChild);
  }

  function run() {
    applyPalette();
    var seen = [];
    var pres = document.querySelectorAll('.entry-content pre, pre');
    for (var i = 0; i < pres.length; i += 1) {
      var target = pres[i].querySelector('code') || pres[i];
      if (seen.indexOf(target) === -1) {
        seen.push(target);
        highlight(target);
      }
    }
    var categories = document.querySelectorAll('.category');
    for (var j = 0; j < categories.length; j += 1) {
      decorate(categories[j]);
    }
    var categoryItems = document.querySelectorAll('.category-item');
    for (var k = 0; k < categoryItems.length; k += 1) {
      decorateCategoryItem(categoryItems[k]);
    }
  }

  function watch() {
    if (typeof MutationObserver !== 'function' || !document.body) return;
    var queued = false;
    new MutationObserver(function (records) {
      for (var i = 0; i < records.length; i += 1) {
        if (records[i].addedNodes.length === 0) continue;
        if (queued) return;
        queued = true;
        setTimeout(function () {
          queued = false;
          run();
        }, 0);
        return;
      }
    }).observe(document.body, { childList: true, subtree: true });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () { run(); watch(); });
  } else {
    run();
    watch();
  }
}());
