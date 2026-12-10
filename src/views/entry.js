/* =========================================================================
 * 记一笔：手动录入 + 粘贴智能拆分
 *   粘贴区实时解析 → 可编辑预览表 → 一键批量入账
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money, todayStr } = UI;

  let form = null;   // 单笔表单状态

  function defaultForm() {
    return {
      kind: 'expense',
      amount: '',
      category: '餐饮',
      wallet: '微信',
      note: '',
      date: todayStr()
    };
  }

  let pasteMode = false;
  let pasteText = '';
  let parsed = { items: [], skipped: [] };

  function render() {
    const st = Store.state;
    if (!form) form = defaultForm();

    const wrap = h('div.col', { style: { gap: '14px' } });

    /* 顶部切换 */
    wrap.appendChild(h('div.row-between',
      h('div.seg',
        segBtn('手动录入', !pasteMode, () => { pasteMode = false; Store.emit(); }),
        segBtn('粘贴识别', pasteMode, () => { pasteMode = true; Store.emit(); })
      ),
      h('div.tiny.muted', pasteMode
        ? '把聊天记录、账单截图里的文字整段粘进来，自动拆分'
        : '逐项填写，适合精确记录')
    ));

    wrap.appendChild(pasteMode ? pastePanel() : manualPanel());

    return wrap;
  }

  function segBtn(label, on, fn) {
    return h('button' + (on ? '.on' : ''), { onclick: fn }, label);
  }

  /* ==================== 手动录入 ==================== */

  function manualPanel() {
    const f = form;
    const cats = Store.CATEGORIES[f.kind];

    const amountInput = h('input.input', {
      type: 'text',
      inputmode: 'decimal',
      placeholder: '0.00',
      value: f.amount,
      style: { fontSize: '26px', fontWeight: '700', padding: '8px 12px',
               fontVariantNumeric: 'tabular-nums', letterSpacing: '-.5px' },
      oninput: (e) => {
        f.amount = e.target.value.replace(/[^\d.]/g, '').replace(/(\..*)\./g, '$1');
        e.target.value = f.amount;
        updateAmountHint();
      }
    });

    const hint = h('div.tiny.muted', { style: { marginTop: '6px' } });

    function updateAmountHint() {
      const v = parseFloat(f.amount);
      if (isFinite(v) && v > 0) {
        const ov = Store.assetOverview();
        const after = f.kind === 'expense'
          ? ov.cash - v
          : ov.cash + v;
        hint.textContent = `记入后现金结余约 ${money(after)}`;
      } else {
        hint.textContent = '';
      }
    }
    updateAmountHint();

    const catGrid = h('div', {
      style: { display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(74px, 1fr))', gap: '6px' }
    }, ...cats.map(c =>
      h('button', {
        style: {
          padding: '9px 4px', borderRadius: '9px', textAlign: 'center',
          border: '1px solid ' + (f.category === c ? 'var(--brand)' : 'var(--line)'),
          background: f.category === c ? 'var(--brand-soft)' : '#fff',
          color: f.category === c ? 'var(--brand-dark)' : 'var(--ink-2)',
          fontSize: '11px', fontWeight: f.category === c ? '700' : '500',
          display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '3px',
          transition: 'all .13s'
        },
        onclick: () => {
          f.category = c;
          Store.emit();
        }
      },
        h('span', { style: { fontSize: '15px' } }, Store.CATEGORY_ICON[c] || '📌'),
        h('span.ellipsis', { style: { maxWidth: '100%' } }, c)
      )
    ));

    // 自定义分类补充
    const isSentinel = Store.isSentinel(f.category);
    const customInput = isSentinel ? h('input.input', {
      placeholder: '补充具体名称，如「宠物医疗」',
      value: f.customDetail || '',
      style: { marginTop: '8px' },
      oninput: (e) => { f.customDetail = e.target.value; }
    }) : null;

    const walletRow = h('div', { style: { display: 'flex', gap: '6px', flexWrap: 'wrap' } },
      ...Store.CATEGORIES.wallets.map(w =>
        h('button', {
          style: {
            padding: '6px 13px', borderRadius: '8px', fontSize: '11.5px',
            border: '1px solid ' + (f.wallet === w ? 'var(--brand)' : 'var(--line)'),
            background: f.wallet === w ? 'var(--brand-soft)' : '#fff',
            color: f.wallet === w ? 'var(--brand-dark)' : 'var(--ink-2)',
            fontWeight: f.wallet === w ? '700' : '500'
          },
          onclick: () => { f.wallet = w; Store.emit(); }
        }, w)
      )
    );

    const save = async () => {
      const amt = parseFloat(f.amount);
      if (!isFinite(amt) || amt <= 0) { UI.toast('请输入正确的金额', 'err'); return; }
      const cat = Store.isSentinel(f.category)
        ? Store.composeCategory(f.category, f.customDetail || '')
        : f.category;

      await Store.saveEntry({
        kind: f.kind,
        amount: Math.round(amt * 100) / 100,
        category: cat,
        wallet: f.wallet,
        note: (f.note || '').trim(),
        date: f.date || todayStr()
      });

      UI.toast(`已记录 ${money(amt)}`, 'ok');
      form = defaultForm();
      form.kind = f.kind;
      form.category = f.kind === 'income' ? '工资薪金' : '餐饮';
      Store.emit();
    };

    return h('div', {
      style: { display: 'grid', gridTemplateColumns: 'minmax(0,1fr) 320px', gap: '14px' }
    },
      /* 左：主要录入 */
      h('div.card',
        h('div.card-head',
          h('div.seg',
            segBtn('支出', f.kind === 'expense', () => {
              f.kind = 'expense'; f.category = '餐饮'; Store.emit();
            }),
            segBtn('收入', f.kind === 'income', () => {
              f.kind = 'income'; f.category = '工资薪金'; Store.emit();
            })
          )
        ),
        h('div', { style: { padding: '18px' } },
          h('div.field',
            h('label', '金额'),
            amountInput,
            hint
          ),
          h('div.field', { style: { marginTop: '16px' } },
            h('label', '分类'),
            catGrid,
            customInput
          ),
          h('div.field', { style: { marginTop: '16px' } },
            h('label', '支付账户'),
            walletRow
          )
        )
      ),

      /* 右：日期备注 + 保存 */
      h('div.col', { style: { gap: '14px' } },
        h('div.card',
          h('div.card-head', h('h3', '时间与备注')),
          h('div', { style: { padding: '16px 18px' } },
            h('div.field',
              h('label', '日期'),
              h('input.input', {
                type: 'date',
                value: f.date,
                onchange: (e) => { f.date = e.target.value; }
              })
            ),
            h('div.field',
              h('label', '备注'),
              h('textarea.textarea', {
                placeholder: '记点什么…',
                style: { minHeight: '64px' },
                oninput: (e) => { f.note = e.target.value; }
              }, f.note || '')
            )
          )
        ),
        h('button.btn.btn-primary', {
          style: { padding: '12px', fontSize: '13px' },
          onclick: save
        }, '保存这笔' + (f.kind === 'income' ? '收入' : '支出'))
      )
    );
  }

  /* ==================== 粘贴识别 ==================== */

  function pastePanel() {
    const ta = h('textarea.textarea', {
      placeholder:
        '把任意内容粘进来，每行一笔，例如：\n' +
        '午餐 38 微信\n' +
        '打车 25.5 支付宝 昨天\n' +
        '2026-12-09 超市采购 268 支付宝\n' +
        '工资 +18600 银行卡\n' +
        '看电影 68 支付宝；爆米花 25 微信',
      style: { minHeight: '132px', fontFamily: 'var(--mono)', fontSize: '11.5px', lineHeight: '1.75' },
      oninput: (e) => {
        pasteText = e.target.value;
        parsed = VLParse.parse(pasteText);
        refreshPreview();
      }
    }, pasteText || '');

    const previewBox = h('div');

    const btnPaste = h('button.btn.btn-ghost.btn-sm', '📋 从剪贴板读取');
    btnPaste.addEventListener('click', async () => {
      const txt = await VaultAPI.readClipboard();
      if (!txt) { UI.toast('剪贴板是空的', 'err'); return; }
      pasteText = txt;
      ta.value = txt;
      parsed = VLParse.parse(txt);
      refreshPreview();
      UI.toast(`已读取 ${txt.length} 个字符`, 'ok');
    });

    const btnClear = h('button.btn.btn-ghost.btn-sm', '清空');
    btnClear.addEventListener('click', () => {
      pasteText = '';
      ta.value = '';
      parsed = { items: [], skipped: [] };
      refreshPreview();
    });

    const btnCommit = h('button.btn.btn-primary', { style: { padding: '11px 22px' } }, '批量入账');

    function refreshPreview() {
      UI.clear(previewBox);
      const { items, skipped } = parsed;

      if (!pasteText.trim()) {
        previewBox.appendChild(h('div.empty', { style: { padding: '34px 20px' } },
          h('div.big', '📋'),
          h('p', '粘贴内容后，这里会显示拆分结果')
        ));
        updateCommit();
        return;
      }

      if (!items.length) {
        previewBox.appendChild(h('div.empty', { style: { padding: '34px 20px' } },
          h('div.big', '⚠'),
          h('p', '没能识别出金额。请确认每行至少包含一个金额数字，例如「午餐 38」。')
        ));
        updateCommit();
        return;
      }

      const summary = h('div.row', { style: { gap: '12px', flexWrap: 'wrap', marginBottom: '10px' } },
        h('span.tag.ok', `识别 ${items.length} 笔`),
        h('span.tag', '收入 ' + money(items.filter(i => i.kind === 'income').reduce((a, b) => a + b.amount, 0))),
        h('span.tag.warn', '支出 ' + money(items.filter(i => i.kind === 'expense').reduce((a, b) => a + b.amount, 0))),
        skipped.length ? h('span.tag.danger', `跳过 ${skipped.length} 行`) : null
      );

      const rows = [];
      const editable = items.map((it, idx) => Object.assign({}, it, { _idx: idx }));

      const table = h('table.tbl',
        h('thead', h('tr',
          h('th', { style: { width: '30px' } }, '#'),
          h('th', { style: { width: '88px' } }, '日期'),
          h('th', { style: { width: '52px' } }, '方向'),
          h('th', { class: 'ta-r', style: { width: '86px' } }, '金额'),
          h('th', { style: { width: '96px' } }, '分类'),
          h('th', { style: { width: '74px' } }, '账户'),
          h('th', '', '备注'),
          h('th', { style: { width: '34px' } }, '')
        )),
        h('tbody', ...editable.map(it => rowFor(it)))
      );

      function rowFor(it) {
        const tr = h('tr');

        const kindSel = h('select', {
          style: { border: 'none', background: 'none', fontSize: '11px', fontWeight: '600',
                   color: it.kind === 'income' ? 'var(--ok)' : 'var(--ink-2)', cursor: 'pointer' },
          onchange: (e) => {
            it.kind = e.target.value;
            if (it.kind === 'income' && Store.CATEGORIES.expense.includes(it.category)) {
              it.category = '其他收入';
            } else if (it.kind === 'expense' && Store.CATEGORIES.income.includes(it.category)) {
              it.category = '其他支出';
            }
            refreshPreview();
          }
        },
          h('option', { value: 'expense', selected: it.kind === 'expense' }, '支出'),
          h('option', { value: 'income', selected: it.kind === 'income' }, '收入')
        );

        const amtInput = h('input', {
          value: String(it.amount),
          style: {
            width: '100%', border: '1px solid transparent', borderRadius: '5px',
            padding: '2px 4px', textAlign: 'right', fontSize: '12px', fontWeight: '700',
            fontVariantNumeric: 'tabular-nums', background: 'transparent', outline: 'none'
          },
          onfocus: (e) => { e.target.style.borderColor = 'var(--line)'; e.target.style.background = '#fff'; },
          onblur: (e) => { e.target.style.borderColor = 'transparent'; e.target.style.background = 'transparent'; },
          oninput: (e) => {
            const v = parseFloat(e.target.value.replace(/[^\d.]/g, ''));
            it.amount = isFinite(v) ? v : 0;
          }
        });

        const catSel = h('select', {
          style: { border: 'none', background: 'none', fontSize: '11px', cursor: 'pointer', width: '100%' },
          onchange: (e) => { it.category = e.target.value; }
        }, ...categoryOptions(it.category, it.kind));

        const walSel = h('select', {
          style: { border: 'none', background: 'none', fontSize: '11px', cursor: 'pointer', width: '100%' },
          onchange: (e) => { it.wallet = e.target.value; }
        }, ...Store.CATEGORIES.wallets.map(w =>
          h('option', { value: w, selected: it.wallet === w }, w)
        ));

        const noteInput = h('input', {
          value: it.note || '',
          placeholder: '—',
          style: {
            width: '100%', border: '1px solid transparent', borderRadius: '5px',
            padding: '2px 4px', fontSize: '11px', background: 'transparent', outline: 'none'
          },
          onfocus: (e) => { e.target.style.borderColor = 'var(--line)'; e.target.style.background = '#fff'; },
          onblur: (e) => { e.target.style.borderColor = 'transparent'; e.target.style.background = 'transparent'; },
          oninput: (e) => { it.note = e.target.value; }
        });

        const del = h('button', {
          style: { color: 'var(--ink-4)', fontSize: '13px', padding: '2px 5px', borderRadius: '5px' },
          title: '移除这一笔',
          onmouseenter: (e) => { e.target.style.color = 'var(--danger)'; },
          onmouseleave: (e) => { e.target.style.color = 'var(--ink-4)'; },
          onclick: () => {
            parsed.items.splice(parsed.items.indexOf(it), 1);
            refreshPreview();
          }
        }, '✕');

        tr.appendChild(h('td', { style: { color: 'var(--ink-4)', fontSize: '10.5px' } }, String(it._idx + 1)));
        tr.appendChild(h('td',
          h('input', {
            type: 'date',
            value: it.date,
            style: { border: 'none', background: 'none', fontSize: '10.5px', cursor: 'pointer' },
            onchange: (e) => { it.date = e.target.value; }
          })
        ));
        tr.appendChild(h('td', kindSel));
        tr.appendChild(h('td', { class: 'ta-r' }, amtInput));
        tr.appendChild(h('td', catSel));
        tr.appendChild(h('td', walSel));
        tr.appendChild(h('td', noteInput));
        tr.appendChild(h('td', del));
        return tr;
      }

      previewBox.appendChild(summary);
      previewBox.appendChild(h('div', {
        style: { maxHeight: '330px', overflowY: 'auto', border: '1px solid var(--line)', borderRadius: '9px' }
      }, table));

      if (skipped.length) {
        previewBox.appendChild(h('div.hint-box', { style: { marginTop: '10px' } },
          h('div', { style: { fontWeight: '700', marginBottom: '4px' } }, '以下内容未能识别，已跳过：'),
          ...skipped.slice(0, 5).map(s =>
            h('div', { style: { fontFamily: 'var(--mono)', fontSize: '10.5px', opacity: '.75' } }, '· ' + s)
          ),
          skipped.length > 5 ? h('div.tiny.muted', `…共 ${skipped.length} 行`) : null
        ));
      }

      updateCommit();
    }

    function categoryOptions(current, kind) {
      const list = kind === 'income' ? Store.CATEGORIES.income : Store.CATEGORIES.expense;
      const opts = list.map(c => h('option', { value: c, selected: c === current }, c));
      if (!list.includes(current)) {
        opts.unshift(h('option', { value: current, selected: true }, current));
      }
      return opts;
    }

    function updateCommit() {
      const n = parsed.items.length;
      btnCommit.textContent = n ? `批量入账 ${n} 笔` : '批量入账';
      btnCommit.disabled = n === 0;
      btnCommit.style.opacity = n === 0 ? '.45' : '1';
      btnCommit.style.cursor = n === 0 ? 'not-allowed' : 'pointer';
    }

    btnCommit.addEventListener('click', async () => {
      const items = parsed.items.filter(i => i.amount > 0);
      if (!items.length) { UI.toast('没有可入账的记录', 'err'); return; }
      btnCommit.textContent = '正在加密写入…';
      btnCommit.disabled = true;
      try {
        const n = await Store.addEntries(items.map(i => ({
          kind: i.kind,
          amount: i.amount,
          category: i.category,
          wallet: i.wallet,
          note: i.note || '',
          date: i.date
        })));
        pasteText = '';
        ta.value = '';
        parsed = { items: [], skipped: [] };
        UI.toast(`已成功记录 ${n} 笔`, 'ok');
        Store.state.route = 'ledger';
        Store.emit();
      } catch (err) {
        UI.toast('入账失败：' + err.message, 'err');
        btnCommit.textContent = '批量入账';
        btnCommit.disabled = false;
        updateCommit();
      }
    });

    refreshPreview();

    return h('div', { style: { display: 'grid', gridTemplateColumns: 'minmax(0,1fr)', gap: '14px' } },
      h('div.card',
        h('div.card-head',
          h('h3', '粘贴内容'),
          h('div.actions', btnPaste, btnClear)
        ),
        h('div', { style: { padding: '14px 18px' } }, ta,
          h('div.tiny.muted', { style: { marginTop: '8px', lineHeight: '1.7' } },
            '识别规则：自动提取金额（支持 ¥ 、元、块、千分位）、日期（2026-12-09 / 12月9日 / 昨天 / 前天）、' +
            '收支方向（+ 收入 / − 支出 / 按关键词判断）、分类与支付账户。用「；」分隔可将一行拆成多笔。'
          )
        )
      ),
      h('div.card',
        h('div.card-head',
          h('h3', '识别结果预览'),
          h('div.actions', btnCommit)
        ),
        h('div', { style: { padding: '14px 18px' } }, previewBox)
      )
    );
  }

  Shell.register('entry', { render });
})(window);
