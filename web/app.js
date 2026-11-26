(() => {
  'use strict';
  const HISTORY_KEY = 'spam-checker-history-v1';
  const BLACKLIST_KEY = 'spam-checker-blacklist-v1';
  const $ = (id) => document.getElementById(id);
  let history = read(HISTORY_KEY, []);
  let blacklist = read(BLACKLIST_KEY, []);

  function read(key, fallback) {
    try { const value = JSON.parse(localStorage.getItem(key)); return value ?? fallback; }
    catch { return fallback; }
  }
  function save() {
    try { localStorage.setItem(HISTORY_KEY, JSON.stringify(history.slice(0, 500))); localStorage.setItem(BLACKLIST_KEY, JSON.stringify(blacklist)); }
    catch { toast('端末の保存容量が不足しています'); }
  }
  function esc(value) {
    return String(value).replace(/[&<>"']/g, (char) => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' })[char]);
  }
  function toast(message) {
    const el = $('toast'); el.textContent = message; el.classList.add('show');
    clearTimeout(toast.timer); toast.timer = setTimeout(() => el.classList.remove('show'), 2200);
  }
  function normalizePhone(value) {
    const digits = String(value).replace(/\D/g, '');
    if (digits.startsWith('81')) return digits;
    return digits.startsWith('0') ? `81${digits.slice(1)}` : digits;
  }
  function extractURLs(text) {
    return (String(text).match(/https?:\/\/[^\s<>"』」]+/gi) || []).map((url) => url.replace(/[.,!?;:）)\]}]+$/g, ''));
  }
  function checkEmail(sender, body) {
    const text = `${sender}\n${body}`.toLowerCase(); let score = 0; const reasons = [];
    const patterns = [
      { words:['至急','緊急','アカウント停止','利用停止','本日中','凍結','未払い','本人確認'], points:2, reason:'急がせる表現が含まれています' },
      { words:['パスワード','暗証番号','認証コード','クレジットカード','口座情報','ログインしてください'], points:3, reason:'認証情報や金融情報を求める表現があります' },
      { words:['振込','送金','電子マネー','ギフトカード','未納料金','違約金'], points:2, reason:'送金・支払いを求める表現があります' }
    ];
    for (const group of patterns) if (group.words.some((word) => text.includes(word.toLowerCase()))) { score += group.points; reasons.push(group.reason); }
    const urls = extractURLs(body);
    if (urls.some((url) => {
      try { const host = new URL(url).hostname.toLowerCase(); return host.includes('xn--') || host.split('.').length >= 5 || host.includes('secure-') || host.includes('login-'); }
      catch { return true; }
    })) { score += 3; reasons.push('URLのホスト名に偽装の可能性があります'); }
    if (urls.some((url) => url.toLowerCase().startsWith('http://'))) { score += 2; reasons.push('暗号化されていないHTTPリンクがあります'); }
    const senderDomain = (sender.split('@').pop() || '').toLowerCase();
    if (['gmail.com','yahoo.co.jp','outlook.com'].includes(senderDomain) && ['銀行','カード','au'].some((word) => text.includes(word))) {
      score += 1; reasons.push('表示内容と送信元ドメインの関係を確認してください');
    }
    if (!reasons.length) reasons.push('既知の危険パターンは見つかりませんでした。安全を保証するものではありません');
    return { risk: score >= 5 ? '高' : score >= 2 ? '中' : '低', reasons, urls };
  }
  function addRecord(kind, title, risk, details) {
    history.unshift({ id: crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random()}`, kind, title, risk, details, date: new Date().toISOString() });
    history = history.slice(0, 500); save(); renderHistory();
  }
  function renderResult(verdict) {
    const riskClass = verdict.risk === '高' ? 'high' : verdict.risk === '中' ? 'medium' : 'low';
    const symbol = verdict.risk === '高' ? '!' : verdict.risk === '中' ? '△' : '✓';
    const urlBlock = verdict.urls.length ? `<div class="url-list"><span>本文内で見つかったURL（開かないでください）</span>${verdict.urls.map((url) => `<code>${esc(url)}</code>`).join('<br>')}</div>` : '';
    $('mailResult').innerHTML = `<div class="result-card risk-${riskClass}"><div class="result-top"><div class="risk-symbol">${symbol}</div><div><h3>危険度：${verdict.risk}</h3><p class="risk-caption">端末内の簡易チェック結果です</p></div></div><ul class="reason-list">${verdict.reasons.map((reason) => `<li>${esc(reason)}</li>`).join('')}</ul>${urlBlock}</div>`;
  }
  function renderBlacklist() {
    $('blacklistCount').textContent = `${blacklist.length}件`;
    $('blacklistList').innerHTML = blacklist.length ? blacklist.map((item) => `<div class="list-item"><div class="item-mark">☎</div><div class="item-main"><div class="item-title">${esc(item)}</div><div class="item-meta">この端末のリスト</div></div><button class="delete-button" data-remove="${esc(item)}">削除</button></div>`).join('') : '<div class="empty-state">登録した電話番号はありません</div>';
  }
  function renderHistory() {
    const now = new Date(); const monthRecords = history.filter((record) => {
      const date = new Date(record.date); return date.getMonth() === now.getMonth() && date.getFullYear() === now.getFullYear();
    });
    $('reportMonth').textContent = `${now.getFullYear()}年${now.getMonth()+1}月`;
    $('monthTotal').textContent = monthRecords.length;
    $('monthHigh').textContent = monthRecords.filter((record) => record.risk === '高').length;
    $('monthMedium').textContent = monthRecords.filter((record) => record.risk === '中').length;
    $('historyList').innerHTML = history.length ? history.map((record) => {
      const date = new Date(record.date); const time = `${date.getFullYear()}/${date.getMonth()+1}/${date.getDate()} ${date.toLocaleTimeString('ja-JP',{hour:'2-digit',minute:'2-digit'})}`;
      const riskClass = record.risk === '高' ? 'high' : record.risk === '中' ? 'medium' : 'low';
      return `<div class="list-item"><div class="item-mark">${record.kind === 'メール' ? '✉' : '☎'}</div><div class="item-main"><div class="item-title">${esc(record.title || '(件名なし)')}</div><div class="item-meta">${esc(record.kind)} · ${esc(time)}</div></div><span class="risk-tag ${riskClass}">${esc(record.risk)}</span></div>`;
    }).join('') : '<div class="empty-state">まだ検査履歴はありません</div>';
  }
  function showView(name) {
    document.querySelectorAll('.view').forEach((view) => view.classList.toggle('active', view.id === `view-${name}`));
    document.querySelectorAll('.tab').forEach((tab) => tab.classList.toggle('active', tab.dataset.view === name));
    window.scrollTo({ top: 0, behavior: 'smooth' });
    if (name === 'history') renderHistory(); if (name === 'phone') renderBlacklist();
  }

  document.querySelectorAll('.tab').forEach((tab) => tab.addEventListener('click', () => showView(tab.dataset.view)));
  $('mailForm').addEventListener('submit', (event) => {
    event.preventDefault(); const sender = $('sender').value.trim(); const body = $('mailBody').value.trim();
    if (!body) { toast('メール本文を貼り付けてください'); return; }
    const result = checkEmail(sender, body); renderResult(result);
    addRecord('メール', sender || body.replace(/\s+/g,' ').slice(0,38), result.risk, result.reasons);
    if (result.risk === '高') toast('危険な表現が見つかりました。リンクは開かないでください');
    $('mailResult').scrollIntoView({ behavior:'smooth', block:'nearest' });
  });
  $('phoneSearch').addEventListener('click', () => {
    const number = $('phoneNumber').value.trim();
    if (number.replace(/\D/g,'').length < 8) { toast('電話番号を入力してください'); return; }
    const query = encodeURIComponent(`電話番号 迷惑電話 ${number}`);
    addRecord('電話', number, blacklist.includes(normalizePhone(number)) ? '高' : '中', ['検索サイトや投稿情報は内容と日付を確認してください']);
    window.open(`https://www.google.com/search?q=${query}`, '_blank', 'noopener,noreferrer');
  });
  $('blacklistAdd').addEventListener('click', () => {
    const raw = $('phoneNumber').value.trim(); const number = normalizePhone(raw);
    if (number.length < 8) { toast('電話番号を入力してください'); return; }
    if (blacklist.includes(number)) { toast('すでに登録されています'); return; }
    blacklist.unshift(number); save(); renderBlacklist();
    addRecord('電話', raw, '高', ['自分のブラックリストに登録しました']); toast('この端末のリストに登録しました');
  });
  $('blacklistList').addEventListener('click', (event) => {
    const button = event.target.closest('[data-remove]'); if (!button) return;
    blacklist = blacklist.filter((item) => item !== button.dataset.remove); save(); renderBlacklist(); toast('リストから削除しました');
  });
  $('clearHistory').addEventListener('click', () => {
    if (!history.length) { toast('履歴はありません'); return; }
    if (confirm('検査履歴をすべて削除しますか？')) { history = []; save(); renderHistory(); toast('履歴を削除しました'); }
  });
  $('resetData').addEventListener('click', () => {
    if (confirm('履歴とブラックリストをこの端末から削除します。よろしいですか？')) {
      history = []; blacklist = []; save(); renderHistory(); renderBlacklist(); $('mailResult').innerHTML = ''; toast('保存データを削除しました');
    }
  });
  $('helpButton').addEventListener('click', () => showView('settings'));
  renderHistory(); renderBlacklist();

  if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost')) {
    window.addEventListener('load', () => navigator.serviceWorker.register('./sw.js').catch(() => {}));
  }
})();
