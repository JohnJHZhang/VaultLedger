/* =========================================================================
 * VaultLedger · 加密内核
 * 与原生 SwiftUI 版保持同一设计：
 *   密码 --PBKDF2-HMAC-SHA512(210,000 次, 16B 随机盐)--> 256-bit 密钥（仅内存）
 *   记录 JSON --AES-256-GCM(随机 96-bit IV)--> 密文 --> 落盘
 * 口令本身永不落盘，磁盘只保存随机盐 + 一段固定明文校验块。
 * ========================================================================= */
(function (global) {
  'use strict';

  const enc = new TextEncoder();
  const dec = new TextDecoder();

  const ITERATIONS = 210000;
  const KEY_BITS = 256;
  const CANARY = 'VaultLedger::key-check::v2';

  function b64(bytes) {
    let s = '';
    const arr = new Uint8Array(bytes);
    for (let i = 0; i < arr.length; i++) s += String.fromCharCode(arr[i]);
    return btoa(s);
  }
  function unb64(str) {
    const bin = atob(str);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  function randomBytes(n) {
    const b = new Uint8Array(n);
    crypto.getRandomValues(b);
    return b;
  }

  /** 派生密钥：返回不可导出的 CryptoKey */
  async function deriveKey(password, saltBytes) {
    const base = await crypto.subtle.importKey(
      'raw', enc.encode(password), { name: 'PBKDF2' }, false, ['deriveKey']
    );
    return crypto.subtle.deriveKey(
      {
        name: 'PBKDF2',
        salt: saltBytes,
        iterations: ITERATIONS,
        hash: 'SHA-512'
      },
      base,
      { name: 'AES-GCM', length: KEY_BITS },
      false,               // 不可导出，密钥无法被脚本读出
      ['encrypt', 'decrypt']
    );
  }

  /** 加密字符串 → base64( iv(12) || ciphertext+tag ) */
  async function seal(plaintext, key) {
    const iv = randomBytes(12);
    const ct = await crypto.subtle.encrypt(
      { name: 'AES-GCM', iv, tagLength: 128 },
      key,
      enc.encode(plaintext)
    );
    const merged = new Uint8Array(iv.length + ct.byteLength);
    merged.set(iv, 0);
    merged.set(new Uint8Array(ct), iv.length);
    return b64(merged);
  }

  /** 解密 base64 密文 → 明文字符串；密钥不符或数据被篡改会抛错 */
  async function open(cipherB64, key) {
    const raw = unb64(cipherB64);
    if (raw.length < 13) throw new Error('密文长度异常');
    const iv = raw.slice(0, 12);
    const ct = raw.slice(12);
    const pt = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv, tagLength: 128 },
      key,
      ct
    );
    return dec.decode(pt);
  }

  async function makeVerifier(key) {
    return seal(CANARY, key);
  }

  async function checkVerifier(verifierB64, key) {
    try {
      return (await open(verifierB64, key)) === CANARY;
    } catch {
      return false;
    }
  }

  /** 密钥指纹：HMAC-SHA256(固定串, 密钥) 前 8 字节，仅用于界面展示 */
  async function fingerprint(password, saltBytes) {
    const base = await crypto.subtle.importKey(
      'raw', enc.encode(password), { name: 'PBKDF2' }, false, ['deriveBits']
    );
    const bits = await crypto.subtle.deriveBits(
      { name: 'PBKDF2', salt: saltBytes, iterations: ITERATIONS, hash: 'SHA-512' },
      base, 256
    );
    const hk = await crypto.subtle.importKey(
      'raw', bits, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']
    );
    const mac = await crypto.subtle.sign('HMAC', hk, enc.encode('VaultLedger.fp'));
    return Array.from(new Uint8Array(mac).slice(0, 8))
      .map(x => x.toString(16).toUpperCase().padStart(2, '0')).join('');
  }

  async function sha256Hex(text) {
    const d = await crypto.subtle.digest('SHA-256', enc.encode(text));
    return Array.from(new Uint8Array(d)).map(x => x.toString(16).padStart(2, '0')).join('');
  }

  global.VLCrypto = {
    ITERATIONS,
    CANARY,
    randomBytes,
    b64,
    unb64,
    deriveKey,
    seal,
    open,
    makeVerifier,
    checkVerifier,
    fingerprint,
    sha256Hex
  };
})(window);
