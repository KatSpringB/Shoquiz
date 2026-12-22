//
//  QuizHTMLBuilder.swift
//  QuizHTMLBuilder
//
//  Created by kat on 9/28/26.
//


import Foundation

enum QuizHTMLBuilder {

    static func html(title: String, quizJSON: String) -> String {
        let safeTitle = title
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")

        return part1 + safeTitle + part2 + quizJSON + part3
    }

    private static let part1 = #"""
<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>
"""#

    private static let part2 = #"""
</title><style>
:root{color-scheme:light dark;--bg:#f2f2f7;--card:#fff;--fg:#111;--sub:#6b7280;--acc:#0a84ff;--ok:#1a7f37;--bad:#c62828;--line:#d1d5db}
@media(prefers-color-scheme:dark){:root{--bg:#000;--card:#1c1c1e;--fg:#f2f2f7;--sub:#9ca3af;--ok:#4ade80;--bad:#f87171;--line:#3a3a3c}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.45 -apple-system,system-ui,sans-serif}
#app{max-width:640px;margin:0 auto;padding:24px 16px}
h1{font-size:28px;margin:8px 0}
.sub,.meta{color:var(--sub);font-size:14px}
.big{font-size:34px;font-weight:700;margin:12px 0 20px}
.card{background:var(--card);border-radius:16px;padding:18px;margin:12px 0}
.q{font-weight:600;font-size:19px;margin:0 0 14px}
.in{width:100%;padding:12px;border-radius:10px;border:1px solid var(--line);background:var(--bg);color:var(--fg);font:inherit;margin-bottom:12px}
.in.inline{width:auto;min-width:140px;display:inline-block;margin:0 4px}
.ta{min-height:130px;resize:vertical}
.mono,.ref{font-family:ui-monospace,Menlo,monospace;font-size:14px}
.ref{white-space:pre-wrap;background:var(--bg);padding:12px;border-radius:10px;margin:12px 0}
.btn{background:var(--acc);color:#fff;border:0;border-radius:12px;padding:12px 20px;font:inherit;font-weight:600;cursor:pointer;margin:6px 8px 6px 0}
.btn.alt{background:var(--card);color:var(--fg);border:1px solid var(--line)}
.opt{display:block;width:100%;text-align:left;background:var(--bg);color:var(--fg);border:2px solid transparent;border-radius:12px;padding:12px;margin:8px 0;font:inherit;cursor:pointer}
.opt.right{border-color:var(--ok)}.opt.wrong{border-color:var(--bad)}
.fb{font-weight:600;margin:8px 0;min-height:24px;white-space:pre-wrap}
.fb.ok{color:var(--ok)}.fb.bad{color:var(--bad)}
.bar{height:6px;background:var(--line);border-radius:3px;overflow:hidden;margin-bottom:8px}
.bar i{display:block;height:100%;background:var(--acc)}
.hide{display:none}.row{display:flex}.chk{display:block;margin:18px 0}
</style></head><body><div id="app"></div><script id="d" type="application/json">
"""#

    private static let part3 = #"""
</script><script>
const Q=JSON.parse(document.getElementById('d').textContent);
const app=document.getElementById('app');
const A=x=>(x&&x[0])||'';
const norm=s=>(s||'').toString().trim().toLowerCase().replace(/\s+/g,' ');
const shuffle=a=>{for(let k=a.length-1;k>0;k--){const j=Math.floor(Math.random()*(k+1));[a[k],a[j]]=[a[j],a[k]];}return a;};
const h=(t,p,...c)=>{const e=document.createElement(t);if(p)for(const k in p){if(k==='class')e.className=p[k];else if(k.startsWith('on'))e[k]=p[k];else e.setAttribute(k,p[k]);}c.flat().forEach(x=>e.append(x));return e;};

let order=[],idx=0,score=0,missed=[],locked=false;

function begin(list,shuf){order=shuf?shuffle(list.slice()):list.slice();idx=0;score=0;missed=[];show();}

function home(){
  const cb=h('input',{type:'checkbox'});
  app.replaceChildren(
    h('h1',0,Q.title||'Quiz'),
    h('p',{class:'sub'},Q.questions.length+' questions'),
    h('label',{class:'chk'},cb,' Shuffle questions'),
    h('button',{class:'btn',onclick:()=>begin(Q.questions,cb.checked)},'Start')
  );
}

function show(){
  if(idx>=order.length)return results();
  locked=false;
  const q=order[idx],t=A(q.type)||'typed';
  const box=h('div',{class:'card'});
  const fb=h('div',{class:'fb'});
  const next=h('button',{class:'btn hide',onclick:()=>{idx++;show();}},idx+1>=order.length?'Finish':'Next');

  function done(ok,msg){
    if(locked)return;locked=true;
    if(ok)score++;else missed.push(q);
    fb.className='fb '+(ok?'ok':'bad');
    fb.textContent=(ok?'Correct! ':'Not quite. ')+(msg||'');
    next.classList.remove('hide');next.focus();
  }

  if(t==='2choice'){
    const right=A(q.checkanswers);
    const opts=shuffle([right,...A(q.wronganswers).split(',').map(s=>s.trim()).filter(Boolean)]);
    const btns=opts.map(o=>h('button',{class:'opt',onclick:e=>{
      if(locked)return;
      const ok=o===right;
      btns.forEach(b=>{if(b.textContent===right)b.classList.add('right');b.disabled=true;});
      if(!ok)e.currentTarget.classList.add('wrong');
      done(ok,'Answer: '+right);
    }},o));
    box.append(h('p',{class:'q'},A(q.prompts)),...btns);

  }else if(t==='blank'){
    const inp=h('input',{class:'in inline',autocomplete:'off'});
    const go=()=>{if(locked)return;inp.disabled=true;done(norm(inp.value)===norm(A(q.blank)),'Answer: '+A(q.blank));};
    inp.onkeydown=e=>{if(e.key==='Enter')go();};
    box.append(h('p',{class:'q'},A(q.start),' ',inp,' ',A(q.end)),h('button',{class:'btn',onclick:go},'Check'));

  }else if(t==='explain'||t==='html'){
    const isH=t==='html',ref=isH?A(q.refrence):A(q.answers);
    const ta=h('textarea',{class:'in ta'+(isH?' mono':''),placeholder:isH?'Write your code…':'Your answer…'});
    const refBox=h('pre',{class:'ref hide'},ref);
    const self=h('div',{class:'row hide'},
      h('button',{class:'btn',onclick:()=>done(true,'')},'I got it'),
      h('button',{class:'btn alt',onclick:()=>done(false,'')},'Missed it'));
    const rev=h('button',{class:'btn',onclick:()=>{refBox.classList.remove('hide');self.classList.remove('hide');rev.classList.add('hide');}},'Reveal answer');
    box.append(h('p',{class:'q'},A(q.prompts)),ta,rev,refBox,self);

  }else{
    const inp=h('input',{class:'in',placeholder:'Your answer',autocomplete:'off'});
    const go=()=>{if(locked)return;inp.disabled=true;done(norm(inp.value)===norm(A(q.answers)),'Answer: '+A(q.answers));};
    inp.onkeydown=e=>{if(e.key==='Enter')go();};
    box.append(h('p',{class:'q'},A(q.prompts)),inp,h('button',{class:'btn',onclick:go},'Check'));
  }

  app.replaceChildren(
    h('div',{class:'bar'},h('i',{style:'width:'+(idx/order.length*100)+'%'})),
    h('div',{class:'meta'},'Question '+(idx+1)+' of '+order.length),
    box,fb,next
  );
  const f=box.querySelector('input,textarea');if(f)f.focus();
}

function results(){
  const pct=Math.round(score/order.length*100);
  app.replaceChildren(
    h('h1',0,'Done!'),
    h('p',{class:'big'},score+' / '+order.length+' ('+pct+'%)'),
    missed.length?h('button',{class:'btn',onclick:()=>begin(missed.slice(),true)},'Retry missed ('+missed.length+')'):'',
    h('button',{class:'btn alt',onclick:home},'Back to start')
  );
}

home();
</script></body></html>
"""#
}
