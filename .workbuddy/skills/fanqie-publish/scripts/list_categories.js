(() => {
  // 通用探针：抓取当前页面所有「分类/辅助标签」可选项（小说/短故事通道均适用）。
  // 只读，不点击任何触发器（避免把已展开面板 toggle 关闭）。分类面板通常是常驻 DOM。
  const sels = ['.publish-short-category-select-item', '[class*="category-select-item"]', '[class*="category-item"]'];
  let items = [];
  for (const s of sels) {
    // 只取叶子节点，避免把整组容器的拼接文字当成选项
    items = Array.from(document.querySelectorAll(s)).filter(e => e.children.length === 0 || /category-select-item$/.test(e.className));
    if (items.length) break;
  }
  const names = items.map(e => e.innerText.trim()).filter(Boolean);
  const groups = Array.from(document.querySelectorAll('.publish-short-category-select-item-list, [class*="category-select-list"]'));
  return {
    count: names.length,
    allOptions: names,
    groups: groups.map((g, i) => ({ i, items: Array.from(g.querySelectorAll(sels.join(','))).map(x => x.innerText.trim()) })),
    active: items.filter(e => /active|selected|checked/i.test(e.className)).map(e => e.innerText.trim())
  };
})()
