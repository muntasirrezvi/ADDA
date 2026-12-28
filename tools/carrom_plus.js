// Carrom against the computer, as played in the app: the prototype's rules and computer players,
// dressed in the same table as the room game (app/lib/ui/carrom_view.dart): 1206 x 1485 layout,
// scaled as one piece. Added by build_web_games.py after the prototype's own script.
(function(){
const TURN=30,K=800/1116;
// ---- opening layout: the same hexagon as the room game
crCoins=function(){const a=[{x:400,y:400,t:'q'}],at=(d,deg,t)=>a.push({x:400+Math.cos(deg*Math.PI/180)*d*CR_RC,y:400+Math.sin(deg*Math.PI/180)*d*CR_RC,t});
 for(let k=0;k<6;k++)at(2.04,16+k*60,k%2?'w':'b');
 for(let k=0;k<12;k++)at(k%2?3.56:4.08,16+k*30,k%2?'b':'w');
 return a.map(o=>({x:o.x,y:o.y,vx:0,vy:0,r:CR_RC,m:1,t:o.t,alive:true}))};
// ---- physics: a coin drops only when its middle is over the hole, and touching coins are stepped back to the
// instant of contact so they leave exactly along the guide line. A potted coin slides into its pocket at once.
crPhys=function(objs,ev){const N=4,dt=1/N;
 for(let s=0;s<N;s++){
  for(const o of objs){if(!o.alive)continue;o.x+=o.vx*dt;o.y+=o.vy*dt;
   if(o.x<CR_A+o.r){o.x=CR_A+o.r;o.vx=Math.abs(o.vx)*.82}else if(o.x>CR_B-o.r){o.x=CR_B-o.r;o.vx=-Math.abs(o.vx)*.82}
   if(o.y<CR_A+o.r){o.y=CR_A+o.r;o.vy=Math.abs(o.vy)*.82}else if(o.y>CR_B-o.r){o.y=CR_B-o.r;o.vy=-Math.abs(o.vy)*.82}}
  for(const o of objs){if(!o.alive)continue;for(const p of CR_PP){const dx=o.x-p[0],dy=o.y-p[1];if(dx*dx+dy*dy<CR_PK*CR_PK){o.alive=false;o.pk=p;o.vx=o.vy=0;if(ev){ev.push(o);if(CR&&ev===CR.ev)CR.fx.push({x:o.x,y:o.y,t:o.t,r:o.r,pk:p,a:0})}break}}}
  for(let i=0;i<objs.length;i++){const a=objs[i];if(!a.alive)continue;for(let j=i+1;j<objs.length;j++){const b=objs[j];if(!b.alive)continue;
   let dx=b.x-a.x,dy=b.y-a.y;const mn=a.r+b.r,d2=dx*dx+dy*dy;if(d2>=mn*mn||d2<1e-6)continue;
   const wx=b.vx-a.vx,wy=b.vy-a.vy,ww=wx*wx+wy*wy,dw=dx*wx+dy*wy;let back=0;
   if(dw<0&&ww>0){back=(dw+Math.sqrt(dw*dw-ww*(d2-mn*mn)))/ww;if(back<0||back>dt)back=0}
   a.x-=a.vx*back;a.y-=a.vy*back;b.x-=b.vx*back;b.y-=b.vy*back;
   dx=b.x-a.x;dy=b.y-a.y;const d=Math.hypot(dx,dy),nx=dx/d,ny=dy/d,rel=(a.vx-b.vx)*nx+(a.vy-b.vy)*ny;
   if(rel>0){const imp=1.9*rel/(1/a.m+1/b.m);a.vx-=imp*nx/a.m;a.vy-=imp*ny/a.m;b.vx+=imp*nx/b.m;b.vy+=imp*ny/b.m}
   a.x+=a.vx*back;a.y+=a.vy*back;b.x+=b.vx*back;b.y+=b.vy*back;
   const ex=b.x-a.x,ey=b.y-a.y,e=Math.hypot(ex,ey);
   if(e>0&&e<mn){const ov=(mn-e)/(a.m+b.m)/e;a.x-=ex*ov*b.m;a.y-=ey*ov*b.m;b.x+=ex*ov*a.m;b.y+=ey*ov*a.m}}}
 }
 let mv=false;for(const o of objs){if(!o.alive)continue;const sp=Math.hypot(o.vx,o.vy);if(sp<.06){o.vx=o.vy=0}else{const f=sp<2?.94:.972;o.vx*=f;o.vy*=f;mv=true}}
 return mv};
// ---- rules (the same as the room game): queen needs a cover, the last coin needs the queen first,
// a striker in the pocket brings back that shot's own coins and one more. No coin is ever lost.
const putBack=t=>{for(let d=0;d<300;d+=7)for(let a=0;a<24;a++){const x=400+Math.cos(a*Math.PI/12)*d,y=400+Math.sin(a*Math.PI/12)*d;
 if(CR.objs.every(o=>!o.alive||Math.hypot(o.x-x,o.y-y)>=o.r+CR_RC+1)){CR.objs.push({x,y,vx:0,vy:0,r:CR_RC,m:1,t,alive:true});return}}};
crSettle=function(){const p=CR.shooter,tm=p%2,own=tm?'b':'w',other=tm?'w':'b';CR.state='settled';
 let mineIn=0,opp=0,q=false,foul=false,note='';
 for(const o of CR.ev){if(o.t==='s')foul=true;else if(o.t==='q')q=true;else if(o.t===own)mineIn++;else opp++}
 CR.objs=CR.objs.filter(o=>o.alive&&o.t!=='s');
 CR.left[1-tm]-=opp;let again=false;
 if(foul){if(q||CR.qp===p){putBack('q');CR.qp=-1}
  for(let i=0;i<mineIn;i++)putBack(own);
  if(CR.left[tm]<9){CR.left[tm]++;putBack(own)}}
 else{CR.left[tm]-=mineIn;
  if(q){if(mineIn){CR.qBy=tm;note='Queen covered'}else{CR.qp=p;note='Queen in! Now cover it'}}
  else if(CR.qp===p){if(mineIn){CR.qBy=tm;note='Queen covered'}else{putBack('q');note='Queen not covered, back to middle'}CR.qp=-1}
  again=mineIn>0||q}
 for(const k of [0,1])if(CR.left[k]<=0&&CR.qBy<0){CR.left[k]=1;putBack(k?'b':'w');if(k===tm){again=false;if(CR.qp===p){putBack('q');CR.qp=-1}}note='Cover the queen before your last coin'}
 CR.tn++;const who=p===0?'You':CR.names[p];
 crMsg(foul?'Foul! Striker in the pocket':note||(again?who+' pocketed · shoots again':opp?who+' pocketed opponent coin':who+' missed'));
 const win=CR.left[0]<=0?0:CR.left[1]<=0?1:CR.tn>=140?(crPts(0)>=crPts(1)?0:1):-1;crUI();
 if(win>=0){CR.done=true;CR.state='over';crStop();crT(()=>crFin(win),1200);return}
 CR.turn=again?p:(p+1)%4;CR.state='wait';crT(crTurn,1900)};
// ---- coins and striker (drawn once, then stamped)
const circle=(g,x,y,r,fill,stroke,w)=>{g.beginPath();g.arc(x,y,r,0,7);if(fill){g.fillStyle=fill;g.fill()}if(stroke){g.strokeStyle=stroke;g.lineWidth=w;g.stroke()}};
function paint(g,kind){ // radius 100 round 0,0
 if(kind==='s'){circle(g,0,0,100,'#e9d9cf');circle(g,0,0,93,'#fbf4f0');circle(g,0,0,77,null,'#e0454b',4.5);
  g.beginPath();for(let i=0;i<32;i++){const a=i*Math.PI/16,r=i%2?45:70;g.lineTo(Math.cos(a)*r,Math.sin(a)*r)}g.closePath();g.stroke();circle(g,0,0,34,null,'#e0454b',3);
  for(let i=0;i<8;i++)circle(g,Math.cos(i*Math.PI/4)*17,Math.sin(i*Math.PI/4)*17,8,'#86b62c');circle(g,0,0,12,'#86b62c');circle(g,0,0,5,'#f4f9e0');return}
 const C={w:['#d9b483','#fff1d6','#f6ddb4','#d6af7d','#fff8eabf'],b:['#111','#474747','#272727','#121212','#5c5c5cbf'],q:['#93060c','#f2222a','#cf0a12','#9a040b','#ff5a5fbf']}[kind];
 circle(g,0,0,100,C[0]);const gr=g.createLinearGradient(0,-94,0,88);gr.addColorStop(0,C[1]);gr.addColorStop(1,C[2]);circle(g,0,-3,91,gr);
 for(const r of [64,36]){circle(g,0,-3,r,null,C[3],9);circle(g,0,2,r,null,C[4],3)}}
const sprites={};
const sprite=kind=>sprites[kind]||(sprites[kind]=(()=>{const c=document.createElement('canvas');c.width=c.height=160;const g=c.getContext('2d');
 g.shadowColor='#40160388';g.shadowBlur=10;g.shadowOffsetX=3;g.shadowOffsetY=9;circle(g,80,80,62,'#8a5a3a');g.shadowColor='transparent';g.translate(80,80);g.scale(.64,.64);paint(g,kind);return c})());
const stamp=(g,o,sink)=>{const h=o.r*80/64*(1-.45*(sink||0));g.drawImage(sprite(o.t),o.x-h,o.y-h,h*2,h*2)};
crCoin=function(g,o,sc){g.save();g.globalAlpha*=Math.min(1,sc*1.6);stamp(g,o,1-sc);g.restore()};
// ---- board, in the reference picture's own units (1116 wide)
const rr=(g,x,y,w,h,r)=>{crRR(g,x,y,w,h,r)};
crBoard=function(g,k){g.save();g.scale(k*K,k*K);
 const rim=(edge,band)=>{rr(g,0,0,1116,1116,78);g.fillStyle=edge;g.fill();rr(g,5,5,1106,1106,73);g.fillStyle=band;g.fill();rr(g,17,17,1082,1082,61);g.fillStyle=edge;g.fill()};
 rim('#3a120c','#6e4640');
 for(const [x,y] of [[0,0],[1,0],[0,1],[1,1]]){g.save();g.beginPath();g.rect(x*971,y*971,145,145);g.clip();rim('#d63d00','#ff6a08');g.restore()}
 g.save();rr(g,22,22,1072,1072,56);g.clip();
 let gr=g.createRadialGradient(558,558,0,558,558,772);gr.addColorStop(0,'#e29e76');gr.addColorStop(.62,'#d8946c');gr.addColorStop(1,'#c27c55');g.fillStyle=gr;g.fillRect(22,22,1072,1072);
 let seed=11;const rnd=()=>(seed=(seed*16807)%2147483647)/2147483647;
 for(let i=0;i<520;i++){const y=22+rnd()*1072,x=-178+rnd()*1072,len=120+rnd()*520,bend=(rnd()-.5)*9;g.beginPath();g.moveTo(x,y);g.quadraticCurveTo(x+len/2,y+bend,x+len,y);
  g.lineWidth=1+rnd()*3.2;g.strokeStyle=(rnd()<.5?'rgba(154,85,48,':'rgba(246,190,150,')+(.03+rnd()*.09)+')';g.stroke()}
 g.shadowColor='#5a2208';g.shadowBlur=40*k*K;g.lineWidth=14;g.strokeStyle='#5a2208';rr(g,15,15,1086,1086,62);g.stroke();g.restore();
 g.save();g.translate(22,22);
 const brown='#93502f';g.lineCap='round';
 const line=(a,b,c,d,w)=>{g.beginPath();g.moveTo(a,b);g.lineTo(c,d);g.lineWidth=w;g.strokeStyle=brown;g.stroke()};
 for(let q=0;q<4;q++){g.save();g.translate(536,536);g.rotate(q*Math.PI/2);g.translate(-536,-536);line(242,132,830,132,4.6);line(242,206,830,206,4.6);
  for(const x of [242,830]){circle(g,x,169,37,null,brown,4.6);circle(g,x,169,26,'#c45e00')}g.restore()}
 const head=(x,y,a)=>{g.beginPath();g.moveTo(x,y);g.lineTo(x-Math.cos(a-.42)*28,y-Math.sin(a-.42)*28);g.lineTo(x-Math.cos(a)*17,y-Math.sin(a)*17);g.lineTo(x-Math.cos(a+.42)*28,y-Math.sin(a+.42)*28);g.closePath();g.fillStyle=brown;g.fill()};
 for(const [mx,my] of [[1,1],[-1,1],[1,-1],[-1,-1]]){g.save();g.translate(536,536);g.scale(mx,my);g.translate(-536,-536);line(362,363,128,128,3.6);head(120,120,-Math.PI*.75);
  g.beginPath();g.arc(326,328,52,-Math.PI/2,Math.PI);g.lineWidth=3.6;g.strokeStyle=brown;g.stroke();head(310,276,Math.PI);head(274,312,-Math.PI/2);g.restore()}
 circle(g,536,536,168,null,brown,3.6);
 for(let i=0;i<8;i++){const a=-Math.PI/2+i*Math.PI/4,len=i%2?158:167,w=i%2?13:11,tx=536+Math.cos(a)*len,ty=536+Math.sin(a)*len,sx=-Math.sin(a)*w,sy=Math.cos(a)*w;
  for(const [s,col] of [[1,'#9c5a36'],[-1,'#b8744c']]){g.beginPath();g.moveTo(536+sx*s,536+sy*s);g.lineTo(tx,ty);g.lineTo(536,536);g.fillStyle=col;g.fill()}}
 for(const [x,y] of [[50,51],[1022,51],[50,1024],[1022,1024]]){circle(g,x,y,53,'#40140566');const p=g.createRadialGradient(x,y,0,x,y,50);p.addColorStop(0,'#333');p.addColorStop(.65,'#1b1b1b');p.addColorStop(1,'#0a0a0a');circle(g,x,y,50,p)}
 g.restore();g.restore()};
const root_=()=>document.getElementById('s-carrom');
crFit=function(){const cv=$('#crCv'),d=Math.min(window.devicePixelRatio||1,3),w=Math.round(cv.getBoundingClientRect().width*d/(root_().getBoundingClientRect().width/root_().offsetWidth||1));if(!w)return;cv.width=cv.height=w;
 const bg=document.createElement('canvas');bg.width=bg.height=w;crBoard(bg.getContext('2d'),w/800);CR.bg=bg};
// ---- one frame: board, glow, coins, aim, striker
crDraw=function(){const cv=$('#crCv'),g=cv.getContext('2d');if(!CR.bg||cv.width!==CR.bg.width)crFit();if(!CR.bg)return;const k=cv.width/800;
 g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,cv.width,cv.height);g.drawImage(CR.bg,0,0);g.setTransform(k,0,0,k,0,0);
 const S=CR.st,show=S&&(CR.state==='aim'||CR.objs.includes(S))&&S.alive;
 // between two physics steps, so 90 and 120 Hz screens stay smooth
 const back=CR.state==='move'?1-Math.min(1,crAcc/16.67):0,at=o=>({x:o.x-o.vx*back,y:o.y-o.vy*back,r:o.r,t:o.t});
 if(show&&CR.state==='aim'){const rg=CR_RS*1.36,turn=performance.now()/3000*Math.PI*2;circle(g,S.x,S.y,rg,'#ff9d00b3');g.save();g.shadowColor='#ffe600';g.shadowBlur=14;circle(g,S.x,S.y,rg,null,'#ffd400',3.6);g.restore();
  for(let i=0;i<4;i++){const a=turn+i*Math.PI/2,c=Math.cos(a),s=Math.sin(a),x=S.x+c*rg,y=S.y+s*rg;g.beginPath();g.moveTo(x-s*9,y+c*9);g.lineTo(x+c*6,y+s*6);g.lineTo(x-c*6,y-s*6);g.fillStyle='#fff200';g.fill()}}
 for(const f of CR.fx){const e=Math.min(1,f.a/14),ee=e*e*(3-2*e);crCoin(g,{x:f.x+(f.pk[0]-f.x)*ee,y:f.y+(f.pk[1]-f.y)*ee,r:f.r,t:f.t},Math.max(0,1-f.a/28))}
 for(const o of CR.objs)if(o.alive&&o.t!=='s')stamp(g,at(o));
 const a=CR.state==='aim'?(CR.turn===0&&CR.pull?CR.pull:CR.show):null;
 if(a&&S){const pow=Math.min(1,Math.max(0,(a.pw-7)/31)),col=`rgb(255,${Math.round(255-196*pow)},${Math.round(255-224*pow)})`,c=Math.cos(a.ang),s=Math.sin(a.ang),t=crRay(S,a.ang);
  for(let d=CR_RS+14;d<t;d+=22)circle(g,S.x+c*d,S.y+s*d,4.3,col);circle(g,S.x,S.y,CR_RS*(1.35+pow),null,col,3.6);
  const gx=S.x+c*t,gy=S.y+s*t,o=CR.objs.find(o=>o.alive&&o!==S&&Math.abs(Math.hypot(o.x-gx,o.y-gy)-(o.r+CR_RS))<1.5);
  if(o){const dx=(o.x-gx)/(o.r+CR_RS),dy=(o.y-gy)/(o.r+CR_RS);circle(g,gx,gy,CR_RS,null,'#fff',3);g.beginPath();g.moveTo(o.x+dx*o.r,o.y+dy*o.r);g.lineTo(o.x+dx*230,o.y+dy*230);g.lineCap='round';g.strokeStyle='#fff';g.lineWidth=3;g.stroke()}}
 if(show)stamp(g,at(S))};
// ---- the table round the board
const root=$('#s-carrom'),el=(cls,html)=>{const d=document.createElement('div');d.className=cls;if(html)d.innerHTML=html;return d};
const stage=el('crk','<b class="crk_t">Carrom</b><button type="button" class="crk_m" aria-label="Menu"><i></i><i></i><i></i></button><div class="crk_b"></div><div class="crk_tr"></div>'+
 [0,1].map(i=>`<div class="crk_p p${i}"><div class="crk_f"></div><svg viewBox="0 0 160 160"><circle cx="80" cy="80" r="73"/></svg><span></span></div><div class="crk_s s${i}"><b>0</b><canvas width="100" height="100"></canvas></div>`).join('')+
 '<div class="crk_menu"><div><button type="button" data-do="new">New game</button><button type="button" data-do="how">How to play</button><button type="button" data-do="exit">Exit game</button><p></p></div></div>');
root.appendChild(stage);
$('.crk_b',stage).appendChild($('.cr_bw',root));
const sl=$('#crSl');stage.insertBefore(sl,$('.crk_menu',stage));
stage.insertBefore($('#crMsg'),$('.crk_menu',stage));
$$('.crk_s canvas',stage).forEach((c,i)=>{const g=c.getContext('2d');g.translate(50,50);g.scale(.47,.47);paint(g,i?'b':'w')});
{const c=document.createElement('canvas');c.width=c.height=80;const g=c.getContext('2d');g.translate(40,40);g.scale(.38,.38);paint(g,'s');stage.style.setProperty('--knob',`url(${c.toDataURL()})`)}
const fit=()=>{const w=root.clientWidth,h=root.clientHeight;if(!w||!h)return;const s=Math.min(w/1206,h/1485);stage.style.transform=`translate(${(w-1206*s)/2}px,${(h-1485*s)/2}px) scale(${s})`;if(CR)crFit()};
window.addEventListener('resize',fit);
const menu=$('.crk_menu',stage);
$('.crk_m',stage).onclick=()=>{menu.querySelector('p').textContent='';menu.classList.add('on')};
menu.addEventListener('click',e=>{const k=e.target.dataset.do;if(k==='how'){menu.querySelector('p').textContent='Slide the bar to place the striker, then put your finger on the board, pull back and let go. You and your partner play white against two computers. 1 point per coin, Queen 3.';return}
 menu.classList.remove('on');if(k==='new')$('#crRe').click();if(k==='exit')$('[data-back]',root).click()});
// left: your team's player, right: the other team's
let face=[null,null];
crUI=function(){const t=CR,turn=t.turn;
 [turn===2?2:0,turn===3?3:1].forEach((p,i)=>{const box=$('.crk_p.p'+i,stage);if(face[i]!==p+':'+t.g){face[i]=p+':'+t.g;box.querySelector('.crk_f').innerHTML=av(t.av[p],118);box.querySelector(':scope>span').textContent=t.names[p]}
  box.classList.toggle('turn',turn===p&&!t.done)});
 [0,1].forEach(i=>{$('.crk_s.s'+i+' b',stage).textContent=crPts(i)})};
const ring=()=>{$$('.crk_p circle',stage).forEach(c=>{c.style.animation='none';void c.getBoundingClientRect();c.style.animation=''})};
// ---- the striker goes to the nearest free place on its line
const LINE=422,START=189;
const free=(p,u)=>{const S=crBasePos(p,u);return CR.objs.every(o=>o===CR.st||!o.alive||Math.hypot(o.x-S.x,o.y-S.y)>=o.r+CR_RS+.5)};
const near=(p,u)=>{u=Math.min(1,Math.max(0,u));if(free(p,u))return u;for(let d=.005;d<=1;d+=.005){if(u-d>=0&&free(p,u-d))return u-d;if(u+d<=1&&free(p,u+d))return u+d}return u};
const place=u=>{CR.u=near(0,u);const S=crBasePos(0,CR.u);CR.st.x=S.x;CR.st.y=S.y;sl.value=Math.round(CR.u*100)};
const mine=()=>CR&&CR.turn===0&&CR.state==='aim';
// ---- turn
const turn0=crTurn;crTurn=function(){turn0();if(CR.done)return;stage.classList.toggle('my',CR.turn===0);ring();
 if(CR.turn===0){place(CR.u);clearTimeout(CR.tt);CR.tt=crT(crAuto,TURN*1000);crMsg('Slide to move Striker')}};
const start0=crStart;crStart=function(){face=[null,null];start0();CR.qp=-1;fit()};
const shoot0=crShoot;crShoot=function(p,sh,noisy){if(CR.state!=='aim'||CR.turn!==p)return;
 if(CR.slide){CR.st.x=CR.slide.x1;CR.st.y=CR.slide.y1;CR.slide=null}
 const h=p%2===0,a=p===0||p===3?START:START+LINE,sign=p===0||p===3?1:-1,u=((h?CR.st.x:CR.st.y)-a)/LINE*sign,S=crBasePos(p,near(p,u));CR.st.x=S.x;CR.st.y=S.y;
 stage.classList.remove('my');if(p===0)crMsg('');shoot0(p,sh,noisy)};
// ---- pull back from anywhere on the board, let go to shoot
(function(){const old=$('#crCv'),cv=old.cloneNode(false);old.replaceWith(cv);let from=null;
 const pull=q=>{const dx=from.x-q.x,dy=from.y-q.y,l=Math.hypot(dx,dy),pr=Math.min(l/246,1);CR.pull=pr<.06?null:{ang:Math.atan2(dy,dx),pr,pw:7+31*pr}};
 cv.addEventListener('pointerdown',e=>{if(!mine())return;try{cv.setPointerCapture(e.pointerId)}catch(_){}from=crXY(e);CR.pull=null;crMsg('')});
 cv.addEventListener('pointermove',e=>{if(from&&mine())pull(crXY(e))});
 cv.addEventListener('pointerup',()=>{if(from&&mine()&&CR.pull)crShoot(0,CR.pull,false);from=null});
 cv.addEventListener('pointercancel',()=>{from=null;if(CR)CR.pull=null});
})();
sl.addEventListener('input',()=>{if(mine()){place(sl.value/100);crMsg('Pull back and let go')}});
const css=document.createElement('style');css.textContent=`
#s-carrom.on{display:block!important;position:fixed;inset:0;z-index:40;padding:0;margin:0;overflow:hidden;background:radial-gradient(ellipse at 50% 42%,#802a12 0,#6c1c0b 55%,#540f05 100%)}
#s-carrom>.hdr,#s-carrom>.cr_seats,#s-carrom>.cr_sc,#s-carrom>.cr_bwo,#s-carrom>.cr_me,#s-carrom>.cr_slw{display:none!important}
.crk{position:absolute;left:0;top:0;width:1206px;height:1485px;transform-origin:0 0!important;transition:none!important;animation:none!important;font-family:Jost,sans-serif;color:#fbe7c8;user-select:none;-webkit-user-select:none}
.crk_t{position:absolute;left:45px;top:52px;font-size:46px;line-height:56px;font-weight:800;color:#fff01f;text-shadow:0 4px 3px #3a0a02cc}
.crk_m{position:absolute;left:1061px;top:2px;width:80px;height:80px;border-radius:50%;border:4px solid #fff07a;background:linear-gradient(#ffe25a,#fdb913);box-shadow:0 4px 8px #0006;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px;padding:0}
.crk_m i{width:36px;height:6px;border-radius:3px;background:#9a4a06}
.crk_b{position:absolute;left:45px;top:124px;width:1116px;height:1116px;border-radius:78px;box-shadow:0 16px 36px #0007}
.crk .cr_bw{width:1116px!important;height:1116px;min-width:0;margin:0;filter:none}
.crk canvas#crCv{width:1116px;height:1116px;border-radius:78px}
.crk_tr{position:absolute;left:262px;top:1290px;width:660px;height:70px;border:11px solid #6b1d0c;border-radius:46px;background:linear-gradient(#7e240f,#a23a14)}
.crk #crSl{position:absolute;left:263px;top:1296px;width:680px;height:80px;margin:0;background:none;-webkit-appearance:none;appearance:none;touch-action:none;opacity:.45}
.crk.my #crSl{opacity:1}.crk:not(.my) #crSl{pointer-events:none}
.crk #crSl::-webkit-slider-thumb{-webkit-appearance:none;width:80px;height:80px;border:0;background:var(--knob) center/80px no-repeat}
.crk #crMsg{position:absolute;left:603px;top:1347px;transform:translateX(-50%);margin:0;min-height:0;width:max-content;max-width:640px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;background:#000;border-radius:22px;padding:6px 26px;font-size:40px;line-height:52px;font-weight:400;color:#fbe7c8;pointer-events:none}
.crk #crMsg:empty{display:none}
.crk #crMsg::after{content:none}
.crk_p{position:absolute;top:1277px;left:45px;width:132px;height:132px}.crk_p.p1{left:1029px}
.crk_f{position:absolute;inset:0;border-radius:50%;border:6px solid #d9730d;box-shadow:0 6px 12px #0006;overflow:hidden;display:grid;place-items:center}
.crk_f .av{width:120px!important;height:120px!important;margin:0}
.crk_p svg{position:absolute;left:-14px;top:-14px;width:160px;height:160px;transform:rotate(-90deg);fill:none;stroke:#fff200;stroke-width:11;opacity:0;pointer-events:none}
.crk_p.turn svg{opacity:1}.crk_p circle{stroke-dasharray:459;animation:crkRing ${TURN}s linear forwards}
@keyframes crkRing{to{stroke-dashoffset:-459}}
.crk_p>span{position:absolute;left:-39px;width:210px;top:143px;font-size:36px;line-height:46px;text-align:center;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.crk_s{position:absolute;left:262px;top:1412px;height:62px;display:flex;align-items:center;gap:10px}.crk_s.s1{left:auto;right:262px;flex-direction:row-reverse}
.crk_s b{width:72px;text-align:center;font-size:50px;font-weight:800;text-shadow:0 4px 3px #3a0a02cc}.crk_s canvas{width:62px!important;height:62px!important;border-radius:0}
.crk_menu{position:absolute;inset:-1500px;display:none;background:#0008;z-index:5}.crk_menu.on{display:block}
.crk_menu>div{position:absolute;left:1703px;top:1860px;width:800px;padding:40px;border-radius:50px;background:#2a0c05f2;border:5px solid #ff6a08;display:flex;flex-direction:column;gap:24px}
.crk_menu button{height:120px;border:0;border-radius:60px;background:linear-gradient(#ffe25a,#fdb913);color:#2a0c05;font:800 46px Jost,sans-serif}
.crk_menu p{margin:0;font-size:36px;line-height:1.45;text-align:center}.crk_menu p:empty{display:none}
`;document.head.appendChild(css);
})();
