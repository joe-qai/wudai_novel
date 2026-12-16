(() => {
  // 番茄发布弹窗智能处理器：每调用一次处理一个弹窗/纠错面板。
  // AI 目标值由环境变量注入占位 __AI_TARGET__（是/否），默认"是"。
  const AI_TARGET = '__AI_TARGET__' === '__AI_TARGET__' ? '是' : '__AI_TARGET__';
  function clickByText(sel, txt){ const e=Array.from(document.querySelectorAll(sel)).find(x=>x.innerText.trim()===txt); if(e){e.click(); return true;} return false; }
  const dlgText=()=>Array.from(document.querySelectorAll('[role=dialog],.modal,[class*=dialog],[class*=Modal]')).filter(d=>d.offsetParent!==null).map(d=>d.innerText).join('|');

  // 智能纠错面板有未忽略项（如把设定地名"废营"判为错字）-> 忽略全部，绝不替换
  const typoTitle=document.querySelector('.typo-title');
  if(typoTitle && /智能纠错\s*\([1-9]/.test(typoTitle.innerText)){
    const ib=Array.from(document.querySelectorAll('button')).find(x=>x.innerText.trim()==='忽略全部');
    if(ib){ib.click(); return 'IGNORE_TYPO';}
  }
  const t=dlgText();
  if(!t) return 'NO_DIALOG';
  if(t.includes('内容检测方式')){ clickByText('button','仅基础检测'); return 'BASIC'; }
  if(t.includes('错别字未修改')){ clickByText('button','提交'); return 'TYPO_CONFIRM'; }
  if(t.includes('发布设置')||t.includes('是否使用AI')){
    // 按目标值（是/否）勾选，校验选中态；选不到目标值就中止，绝不带着错误声明提交
    const target=Array.from(document.querySelectorAll('label')).find(x=>x.innerText.trim()===AI_TARGET);
    if(target && !target.classList.contains('arco-radio-checked')) target.click();
    const ai=Array.from(document.querySelectorAll('label')).filter(x=>/^(是|否)$/.test(x.innerText.trim())).find(x=>x.classList.contains('arco-radio-checked'));
    if(!ai || ai.innerText.trim()!==AI_TARGET) return 'AI_NOT_TARGET_ABORT';
    clickByText('button','确认提交');
    return 'SUBMIT_AI_'+AI_TARGET;
  }
  return 'UNKNOWN:'+t.slice(0,100);
})()
