'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('VaultAPI', {
  // 存储
  loadIndex: () => ipcRenderer.invoke('vault:loadIndex'),
  saveIndex: (obj) => ipcRenderer.invoke('vault:saveIndex', obj),
  loadVault: () => ipcRenderer.invoke('vault:load'),
  saveVault: (obj) => ipcRenderer.invoke('vault:save', obj),
  vaultPath: () => ipcRenderer.invoke('vault:path'),
  vaultStats: () => ipcRenderer.invoke('vault:stats'),

  // 行情与汇率
  fetchQuotes: (list) => ipcRenderer.invoke('quotes:fetch', list),
  fetchFx: (force) => ipcRenderer.invoke('fx:fetch', !!force),

  // 文件
  pickCsv: () => ipcRenderer.invoke('file:pickCsv'),
  saveText: (payload) => ipcRenderer.invoke('file:saveText', payload),
  openExternal: (url) => ipcRenderer.invoke('shell:openExternal', url),
  showItemInFolder: (p) => ipcRenderer.invoke('shell:showItemInFolder', p),
  readClipboard: () => ipcRenderer.invoke('clipboard:read'),

  // 应用信息
  appInfo: () => ipcRenderer.invoke('app:info')
});
