/* =========================================================================
 * 安全中心：加密状态、密钥指纹、改密、锁定、清空、删除账户
 * ========================================================================= */
(function (global) {
  'use strict';
  const { h, money } = UI;

  function render() {
    const st = Store.state;
    const meta = st.session.meta;
    const recs = Store.vaultInfo().records;

    const wrap = h('div.col', { style: { gap: '14px' } });

    const fpEl = h('span.mono', '计算中…');
    VLCrypto.fingerprint(meta.name, VLCrypto.unb64(meta.saltB64))
      .then(fp => { fpEl.textContent = fp; })
      .catch(() => { fpEl.textContent = '—'; });

    const pathEl = h('span.mono', { style: { fontSize: '10px' } }, '读取中…');
    VaultAPI.vaultPath().then(p => { pathEl.textContent = p.db; }).catch(() => {});

    /* 加密状态 */
    wrap.appendChild(h('div.card',
      h('div.card-head',
        h('h3', '加密状态'),
        h('div.actions', h('span.crypto-pill', '🔒 已启用'))
      ),
      h('div', { style: { padding: '18px' } },
        h('div', {
          style: {
            display: 'flex', alignItems: 'center', gap: '16px', padding: '15px',
            background: 'linear-gradient(135deg, #f0f7ff, #e6f2ff)',
            border: '1px solid #d4e6fc', borderRadius: '12px', marginBottom: '16px'
          }
        },
          h('div', {
            style: {
              width: '44px', height: '44px', borderRadius: '13px', flexShrink: 0,
              background: 'var(--brand)', color: '#fff', display: 'flex',
              alignItems: 'center', justifyContent: 'center', fontSize: '20px',
              boxShadow: '0 6px 18px rgba(47,116,208,.3)'
            }
          }, '🔐'),
          h('div', { style: { flex: 1, minWidth: 0 } },
            h('div', { style: { fontSize: '13px', fontWeight: '700', marginBottom: '3px' } },
              '所有业务数据均已加密'),
            h('div', { style: { fontSize: '10.5px', color: 'var(--ink-3)', lineHeight: '1.65' } },
              '流水、预算、债务、持仓以整包 JSON 加密后落盘，密钥仅存在于内存。' +
              '数据库文件被直接拷贝也无法读出任何内容。')
          )
        ),

        h('div', {
          style: { display: 'grid', gridTemplateColumns: 'repeat(2, 1fr)', gap: '14px' }
        },
          infoRow('加密算法', 'AES-256-GCM'),
          infoRow('密钥派生', 'PBKDF2-HMAC-SHA512 · 210,000 次'),
          infoRow('随机盐长度', '16 字节（每账户独立）'),
          infoRow('IV 长度', '96 bit（每条记录随机）'),
          infoRow('密钥指纹', fpEl),
          infoRow('加密记录数', String(recs.length) + ' 条')
        )
      )
    ));

    /* 账户信息 */
    wrap.appendChild(h('div.card',
      h('div.card-head', h('h3', '账户')),
      h('div', { style: { padding: '18px' } },
        h('div', {
          style: { display: 'grid', gridTemplateColumns: 'repeat(2, 1fr)', gap: '14px', marginBottom: '16px' }
        },
          infoRow('账户名称', meta.name),
          infoRow('创建时间', new Date(meta.createdAt).toLocaleString('zh-CN', { hour12: false })),
          infoRow('数据文件', pathEl),
          infoRow('账户数量', String(st.accounts.length) + ' 个')
        ),
        h('div', { style: { display: 'flex', gap: '9px', flexWrap: 'wrap' } },
          h('button.btn.btn-ghost.btn-sm', { onclick: changePassword }, '修改密码'),
          h('button.btn.btn-ghost.btn-sm', {
            onclick: () => { Store.lock(); UI.toast('账本已锁定', 'info'); }
          }, '锁定账本')
        )
      )
    ));

    /* 危险操作 */
    wrap.appendChild(h('div.card', { style: { borderColor: '#f6dde2' } },
      h('div.card-head', { style: { borderBottomColor: '#fae9ec' } },
        h('h3', { style: { color: 'var(--danger)' } }, '危险操作')
      ),
      h('div', { style: { padding: '18px' } },
        h('div.hint-box', {
          style: { background: 'var(--danger-soft)', borderColor: '#f8d5db', color: 'var(--danger)', marginTop: 0, marginBottom: '15px' }
        },
          '⚠️ 以下操作不可撤销。清空或删除前，请先导出备份。'),
        h('div', { style: { display: 'flex', gap: '10px', flexWrap: 'wrap' } },
          h('button.btn.btn-danger.btn-sm', { onclick: clearData }, '清空当前账户数据'),
          h('button.btn.btn-danger.btn-sm', { onclick: deleteAccount }, '删除当前账户')
        )
      )
    ));

    return wrap;

    function infoRow(label, value) {
      return h('div',
        h('div', { style: { fontSize: '10px', color: 'var(--ink-4)', marginBottom: '3px' } }, label),
        h('div', {
          style: { fontSize: '11.5px', fontWeight: '600', wordBreak: 'break-all', lineHeight: '1.5' }
        }, value)
      );
    }
  }

  /* ============ 修改密码 ============ */

  function changePassword() {
    const oldInput = h('input.input', { type: 'password', placeholder: '当前密码' });
    const newInput = h('input.input', { type: 'password', placeholder: '新密码，至少 6 位' });
    const confirmInput = h('input.input', { type: 'password', placeholder: '再次输入新密码' });
    const statusEl = h('div.tiny.muted');

    const save = h('button.btn.btn-primary', '确认修改');
    const cancel = h('button.btn.btn-ghost', '取消');

    const m = UI.openModal({
      title: '修改密码',
      width: '420px',
      body: h('div',
        h('div.hint-box', { style: { marginTop: 0, marginBottom: '13px' } },
          '修改密码会用新密钥重新加密全部记录。改密期间请勿关闭应用。' +
          '如果忘记原密码，将无法修改 —— 这是加密的必然结果。'),
        h('div.field', h('label', '当前密码'), oldInput),
        h('div.field', h('label', '新密码'), newInput),
        h('div.field', { style: { marginBottom: '8px' } }, h('label', '确认新密码'), confirmInput),
        statusEl
      ),
      footer: [cancel, save]
    });

    cancel.addEventListener('click', () => m.close());
    save.addEventListener('click', async () => {
      if (newInput.value !== confirmInput.value) {
        statusEl.textContent = '两次输入的新密码不一致';
        statusEl.style.color = 'var(--danger)';
        return;
      }
      save.textContent = '正在重新加密…';
      save.disabled = true;
      statusEl.textContent = '正在逐条解密并用新密钥重新加密，请稍候…';
      statusEl.style.color = 'var(--ink-3)';
      try {
        const n = await Store.changePassword(oldInput.value, newInput.value);
        m.close();
        UI.toast(`密码已更新，${n} 条记录已重新加密`, 'ok', 3600);
      } catch (err) {
        statusEl.textContent = err.message;
        statusEl.style.color = 'var(--danger)';
        save.textContent = '确认修改';
        save.disabled = false;
      }
    });
  }

  /* ============ 清空数据 ============ */

  async function clearData() {
    const st = Store.state;
    const recs = Store.vaultInfo().records.length;

    const ok = await UI.confirmBox({
      title: '清空当前账户的全部数据？',
      message: `将删除 ${recs} 条加密记录（${st.entries.length} 笔流水、${st.stocks.length} 只持仓、${st.debts.length} 笔债务），账户本身保留。`,
      detail: '此操作不可撤销。建议先到「数据导入导出」导出备份。',
      okText: '确认清空'
    });
    if (!ok) return;

    const typed = await UI.promptBox({
      title: '二次确认',
      message: `请输入账户名「${st.session.meta.name}」以确认清空：`,
      placeholder: st.session.meta.name
    });
    if (typed !== st.session.meta.name) {
      UI.toast('账户名不匹配，已取消', 'err');
      return;
    }

    // 直接清空当前账户记录
    const info = Store.vaultInfo();
    for (const rec of info.records.slice()) {
      await Store.deleteEntry(rec.id).catch(() => {});
    }
    // 逐类型清理剩余
    for (const b of st.budgets.slice()) await Store.deleteBudget(b.id).catch(() => {});
    for (const d of st.debts.slice()) await Store.deleteDebt(d.id).catch(() => {});
    for (const s of st.stocks.slice()) await Store.deleteStock(s.id).catch(() => {});

    UI.toast('账户数据已清空', 'ok');
    Store.emit();
  }

  /* ============ 删除账户 ============ */

  async function deleteAccount() {
    const st = Store.state;
    const meta = st.session.meta;

    const ok = await UI.confirmBox({
      title: '删除账户？',
      message: `账户「${meta.name}」及其全部加密数据将被永久删除。`,
      detail: '本机其他账户不受影响。此操作不可撤销。',
      okText: '删除账户'
    });
    if (!ok) return;

    const typed = await UI.promptBox({
      title: '二次确认',
      message: `请输入账户名「${meta.name}」以确认删除：`,
      placeholder: meta.name
    });
    if (typed !== meta.name) {
      UI.toast('账户名不匹配，已取消', 'err');
      return;
    }

    await Store.deleteAccount(meta);
    UI.toast('账户已删除', 'ok');
  }

  Shell.register('security', { render });
})(window);
