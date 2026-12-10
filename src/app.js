/* =========================================================================
 * 应用入口：订阅状态变化并渲染
 * ========================================================================= */
(function (global) {
  'use strict';

  function platformClass() {
    const p = (Store.state.appInfo && Store.state.appInfo.platform) || '';
    if (p === 'win32') document.body.classList.add('platform-win');
    if (p === 'darwin') document.body.classList.add('platform-mac');
  }

  let rendering = false;
  let pending = false;

  function paint() {
    if (rendering) { pending = true; return; }
    rendering = true;

    try {
      const st = Store.state;
      if (!st.ready) {
        const root = document.getElementById('root');
        UI.mount(root, UI.h('div.auth-wrap',
          UI.h('div', { style: { color: 'var(--ink-4)', fontSize: '12px' } }, '正在初始化…')));
        return;
      }

      if (!st.session) AuthView.render();
      else Shell.render();
    } catch (err) {
      console.error('render failed', err);
    } finally {
      rendering = false;
      if (pending) { pending = false; paint(); }
    }
  }

  Store.subscribe(paint);

  // 若干操作会在 Store 内部触发多次 emit，用微任务合并重绘
  window.addEventListener('DOMContentLoaded', async () => {
    platformClass();
    await Store.boot();
    paint();
  });

  // 全局快捷键
  document.addEventListener('keydown', (e) => {
    const st = Store.state;
    if (!st.session) return;

    const mod = e.metaKey || e.ctrlKey;
    if (mod && e.key === 'l') {
      e.preventDefault();
      Store.lock();
      UI.toast('账本已锁定', 'info');
    }
    if (mod && e.key === 'n') {
      e.preventDefault();
      st.route = 'entry';
      Store.emit();
    }
  });

  window.addEventListener('error', (e) => {
    console.error('uncaught', e.error || e.message);
  });
})(window);
