/* Minimal Miniflux code highlighter: DOM-safe, inline, no external assets. */
(function () {
  'use strict';

  var MAX_CHARS = 120000;
  var re = /(\/\/[^\n]*|#[^\n]*|\/\*[\s\S]*?\*\/)|(`(?:\\.|[^`\\])*`|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|\b(0x[\da-fA-F]+|\d+(?:\.\d+)?)\b|\b(const|let|var|function|return|if|else|for|while|class|import|from|export|def|lambda|try|except|finally|with|as|in|is|not|and|or|true|false|null|none|True|False|None|sudo|apt|dnf|pacman|kubectl|docker|podman|systemctl|curl|echo|cd|ls|git|flux|miniflux)\b|\b([A-Za-z_$][\w$]*)(?=\s*\()/g;

  function className(match) {
    if (match[1]) return 'tok-comment';
    if (match[2]) return 'tok-string';
    if (match[3]) return 'tok-number';
    if (match[4]) return 'tok-keyword';
    if (match[5]) return 'tok-function';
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

  function run() {
    var seen = [];
    var pres = document.querySelectorAll('.entry-content pre, pre');
    for (var i = 0; i < pres.length; i += 1) {
      var target = pres[i].querySelector('code') || pres[i];
      if (seen.indexOf(target) === -1) {
        seen.push(target);
        highlight(target);
      }
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', run);
  } else {
    run();
  }
}());
