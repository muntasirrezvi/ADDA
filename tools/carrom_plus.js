// Carrom as played in the app: the prototype's game with an opening layout that does not overlap,
// a striker that never sits on a coin, easier aiming and a longer turn.
// Added by build_web_games.py after the prototype's own script.
(function(){
const TURN=30;
// ---- opening layout: a tight hexagon around the queen, no coin on top of another
crCoins=function(){const d=CR_RC*2+.6,a=[{x:400,y:400,t:'q'}],at=(r,an,t)=>a.push({x:400+Math.cos(an)*r,y:400+Math.sin(an)*r,t});
 for(let k=0;k<6;k++)at(d,k*Math.PI/3,k%2?'b':'w');
 for(let k=0;k<12;k++)at(k%2?d*Math.sqrt(3):d*2,k*Math.PI/6,k%4<2?'w':'b');
 return a.map(o=>({x:o.x,y:o.y,vx:0,vy:0,r:CR_RC,m:1,t:o.t,alive:true}))};
// ---- the striker goes to the nearest free place on its line
const free=(p,u)=>{const S=crBasePos(p,u);return CR.objs.every(o=>o===CR.st||!o.alive||Math.hypot(o.x-S.x,o.y-S.y)>=o.r+CR_RS+.5)};
const near=(p,u)=>{u=Math.min(1,Math.max(0,u));if(free(p,u))return u;for(let d=.005;d<=1;d+=.005){if(u-d>=0&&free(p,u-d))return u-d;if(u+d<=1&&free(p,u+d))return u+d}return u};
const place=u=>{CR.u=near(0,u);const S=crBasePos(0,CR.u);CR.st.x=S.x;CR.st.y=S.y;$('#crSl').value=Math.round(CR.u*100)};
// ---- controls in the player bar: tap the bar to set power, STRIKE to shoot a locked aim
let lock=null,power=.55;
const bar=()=>$('#crMe .cr_pwb'),btn=()=>$('#crGo');
const meter=v=>{$('#crPwF').style.width=Math.round(v*100)+'%'};
const shot=(ang,pr)=>({ang,pr,pw:7+31*pr});
const unlock=()=>{lock=null;if(btn())btn().classList.remove('on')};
const lockAim=ang=>{lock=shot(ang,power);CR.pull=lock;meter(power);btn().classList.add('on');crMsg('Set power on the bar · then STRIKE')};
const mine=()=>CR&&CR.turn===0&&CR.state==='aim';
const controls=()=>{if(btn())return;const b=document.createElement('button');b.id='crGo';b.type='button';b.textContent='STRIKE';$('#crMe').insertBefore(b,$('#crMe .cr_tm'));
 b.addEventListener('click',()=>{if(mine()&&lock){const s=lock;unlock();crShoot(0,s,false)}});
 let on=false;const set=e=>{const r=bar().getBoundingClientRect();power=Math.min(1,Math.max(.12,(e.clientX-r.left)/r.width));meter(power);if(lock){lock=shot(lock.ang,power);CR.pull=lock}};
 bar().addEventListener('pointerdown',e=>{if(!mine())return;on=true;try{bar().setPointerCapture(e.pointerId)}catch(_){}set(e)});
 bar().addEventListener('pointermove',e=>{if(on&&mine())set(e)});
 ['pointerup','pointercancel'].forEach(n=>bar().addEventListener(n,()=>{on=false}))};
// ---- turn
const turn0=crTurn;crTurn=function(){turn0();if(CR.done)return;unlock();controls();
 const t=$('#crMe .cr_tm');if(t)t.style.animationDuration=TURN+'s';
 if(CR.turn===0){place(CR.u);clearTimeout(CR.tt);CR.tt=crT(crAuto,TURN*1000);crMsg('Slide the striker · pull back, or tap where to shoot · '+TURN+'s')}};
const shoot0=crShoot;crShoot=function(p,sh,noisy){if(CR.state!=='aim'||CR.turn!==p)return;
 if(CR.slide){CR.st.x=CR.slide.x1;CR.st.y=CR.slide.y1;CR.slide=null}
 const h=p%2===0,a=p===0?150:p===2?650:p===1?650:150,sign=p===0||p===3?1:-1,u=((h?CR.st.x:CR.st.y)-a)/500*sign,S=crBasePos(p,near(p,u));CR.st.x=S.x;CR.st.y=S.y;
 unlock();if(p===0)crMsg('Nice shot');shoot0(p,sh,noisy)};
const auto0=crAuto;crAuto=function(){if(!mine())return;if(lock){const s=lock;unlock();crShoot(0,s,false)}else auto0()};
// ---- touch: a fresh canvas, so only these handlers are on it
(function(){const old=$('#crCv'),cv=old.cloneNode(false);old.replaceWith(cv);let mode=null,from=null;
 const near0=q=>Math.hypot(q.x-CR.st.x,q.y-CR.st.y)<75;
 const pull=q=>{const dx=CR.st.x-q.x,dy=CR.st.y-q.y,l=Math.hypot(dx,dy);if(l<22){CR.pull=null;meter(0);return}const pr=Math.min(l/230,1);CR.pull=shot(Math.atan2(dy,dx),pr);meter(pr)};
 const aim=q=>{if(Math.hypot(q.x-CR.st.x,q.y-CR.st.y)<30)return;lockAim(Math.atan2(q.y-CR.st.y,q.x-CR.st.x))};
 cv.addEventListener('pointerdown',e=>{if(!mine())return;try{cv.setPointerCapture(e.pointerId)}catch(_){}from=crXY(e);
  if(near0(from)){mode='start';unlock();CR.pull=null}else if(from.y<CR.st.y-10){mode='aim';aim(from)}else{mode='pull';unlock();pull(from)}});
 cv.addEventListener('pointermove',e=>{if(!mode||!mine())return;const q=crXY(e);
  if(mode==='start'){const dx=Math.abs(q.x-from.x),dy=Math.abs(q.y-from.y);if(Math.hypot(dx,dy)<20)return;mode=dx>dy*2.2?'slide':'pull'}
  if(mode==='slide'){place((q.x-150)/500);CR.pull=null;meter(0)}else if(mode==='aim')aim(q);else pull(q)});
 cv.addEventListener('pointerup',()=>{if(mode==='pull'&&mine()&&CR.pull&&CR.pull.pr>.1)crShoot(0,CR.pull,false);else if(mode!=='aim'){CR.pull=null;meter(0)}mode=null});
 cv.addEventListener('pointercancel',()=>{mode=null;if(CR&&!lock){CR.pull=null;meter(0)}});
})();
$('#crSl').addEventListener('input',()=>{if(mine()){place($('#crSl').value/100);if(lock){CR.pull=lock}}});
// ---- guide: where the first coin hit will send that coin
const draw0=crDraw;crDraw=function(){draw0();const a=CR.state==='aim'?(CR.turn===0&&CR.pull?CR.pull:CR.show):null;if(!a||!CR.st)return;
 const g=$('#crCv').getContext('2d'),S=CR.st,t=crRay(S,a.ang),gx=S.x+Math.cos(a.ang)*t,gy=S.y+Math.sin(a.ang)*t;
 const c=CR.objs.find(o=>o.alive&&o!==S&&Math.abs(Math.hypot(o.x-gx,o.y-gy)-(o.r+CR_RS))<1.5);if(!c)return;
 const dx=(c.x-gx)/(c.r+CR_RS),dy=(c.y-gy)/(c.r+CR_RS),ex=c.x+dx*130,ey=c.y+dy*130;
 g.save();g.lineCap='round';g.strokeStyle='#1b7f4a';g.fillStyle='#1b7f4a';g.lineWidth=5;g.beginPath();g.moveTo(c.x+dx*c.r,c.y+dy*c.r);g.lineTo(ex,ey);g.stroke();
 g.beginPath();g.moveTo(ex+dx*14,ey+dy*14);g.lineTo(ex-dy*10,ey+dx*10);g.lineTo(ex+dy*10,ey-dx*10);g.fill();g.restore()};
})();
