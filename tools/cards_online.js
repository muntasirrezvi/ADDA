// Card 29 and Hazari played live with people: the same tables as against the computer, but the cards,
// turns and rules come from the server. The app calls ctOnline(view) with what this player may see
// and receives the player's moves as messages. Added after the prototype's own script.
(function(){
let kind=null,seq=-1,busy=0,shown='',take=0;
const post=m=>window.AddaApp&&AddaApp.postMessage(JSON.stringify(m));
const send=m=>{if(Date.now()-busy<700)return false;busy=Date.now();post(m);return true};
const card=k=>({s:k[0],r:k[1]});
const c9Play0=c9Play,hzConfirm0=hzConfirm;
c9Play=(p,k)=>{if(kind!=='c29')return c9Play0(p,k);if(C9.turn!==0||C9.phase!=='play')return;if(send({t:'play',card:k.s+k.r})){c9Stop();C9.phase='sent';c9Render()}};
hzConfirm=()=>{if(kind!=='hazari')return hzConfirm0();if(HZ.phase!=='arrange'||HZ.tray.length)return;if(!send({t:'arrange',groups:HZ.mine.map(g=>g.map(c=>c.id))}))return;hzStop();HZ.phase='sent';$('#hzBot').innerHTML='';hzMsg('Waiting for the other players…')};
const open=id=>{tgMode='friends';window.ADDA=null;go(id);window.ADDA=id};
const over=(html,again)=>{rmO(`<img class="rm5i" src="g/gm-winner.webp" alt="">${html}<div class="rm5c" style="grid-template-columns:1fr 1fr"><button id="ctAg" style="background:var(--gg);color:#231604;border:0">${again}</button><button id="ctLb">Close</button></div>`);
 $('#ctAg').onclick=()=>{rmC();post({t:'next'})};$('#ctLb').onclick=()=>{rmC();post({t:'close'})}};

function c29(v){
 const me=v.seat,abs=r=>(r+me)%4,rel=p=>p<0?-1:(p-me+4)%4,team=a=>[a[me%2],a[1-me%2]];
 if(kind!=='c29'){kind='c29';open('c29');c9Stop();c9Gid++;C9=null;$('#c9Re').style.display='none'}
 c9Stop();clearTimeout(take);
 const names=[0,1,2,3].map(r=>r===0?'You':v.names[abs(r)]),turn=rel(v.turn);
 if(!C9){C9={g:c9Gid,av:[0,2,1,3],flipped:false,tt:0};$('#c9Me').innerHTML=`${av(0,34)}<b>You</b><u class="c9_td c9a"></u><em class="c9_n" id="c9Cn">4</em><i class="c9_tm"></i>`}
 if(!v.rev)C9.flipped=false;
 const trick=v.trick.map(t=>({p:rel(t[0]),card:card(t[1])})),last=[null,null,null,null];trick.forEach(t=>last[t.p]=t.card);
 const fresh=v.phase==='play'&&trick.length?trick[trick.length-1].p:-1;
 Object.assign(C9,{names,hands:[0,1,2,3].map(r=>r===0?c9Hs(v.hand.map(card)):Array(v.counts[abs(r)]).fill({s:'s',r:'7'})),
  phase:v.phase,bid:v.bid,bidder:rel(v.bidder),trump:v.trump,rev:v.rev,turn,trick,last,won:team(v.won),tricks:v.tricks,winP:rel(v.winp),pp:v.pp,pops:fresh,
  single:rel(v.single),mar:v.mar==null?null:(v.mar+me)%2,ind:null,take:false});
 c9GS=team(v.gs);
 if(v.phase!=='done')rmC();
 c9Render();
 const mine=turn===0;
 if(v.phase==='bid'&&mine){const need=v.bid?v.bid+1:16,opts=[];for(let x=need;x<=Math.min(28,need+7);x++)opts.push(x);
  rmO(`<h3 style="text-align:center">Your bid</h3><div class="rm5t">${v.bid?'Current bid '+v.bid+' by '+names[rel(v.bidder)]:'No bid yet'}${v.forced?' · you must bid':''}</div><div class="c9_bd">${opts.map(x=>`<button data-bv="${x}">${x}</button>`).join('')}</div>${v.forced?'':'<div class="rm5c" style="grid-template-columns:1fr"><button id="c9Pass">Pass</button></div>'}`);
  const done=x=>{if(send({t:'bid',v:x}))rmC()};$$('[data-bv]').forEach(b=>b.onclick=()=>done(+b.dataset.bv));if(!v.forced)$('#c9Pass').onclick=()=>done(0);c9Msg('Your bid · min 16 · 10s')}
 else if(v.phase==='trump'&&mine){rmO(`<h3 style="text-align:center">Choose trump</h3><div class="rm5t">Your bid is ${v.bid}. The trump stays hidden.</div><div class="c9_su">${'shdc'.split('').map(s=>`<button data-su="${s}" style="--sc:${C9_SC[s]}" aria-label="${C9_NM[s]}">${C9_SU[s]}</button>`).join('')}</div><div class="c9_su2"><button data-su="j"><b>Joker</b><small>No trump at all</small></button><button data-su="7"><b>7th card</b><small>Suit of your 7th card</small></button></div>`);
  $$('[data-su]').forEach(x=>x.onclick=()=>{if(send({t:'trump',s:x.dataset.su}))rmC()});c9Msg('Choose trump · 10s')}
 else if(v.phase==='single'&&mine){rmO(`<h3 style="text-align:center">Single hand?</h3><div class="rm5t">Play alone against everyone. Your partner sits out. Win all 8 tricks: +3 game points. Lose one trick: −3.</div><div class="rm5c" style="grid-template-columns:1fr 1fr"><button id="c9Sy" style="background:var(--gg);color:#231604;border:0">Single hand</button><button id="c9Sn">No, normal play</button></div>`);
  const pick=y=>{if(send({t:'single',yes:y}))rmC()};$('#c9Sy').onclick=()=>pick(true);$('#c9Sn').onclick=()=>pick(false);c9Msg('Single hand? · 10s')}
 else if(v.phase==='play'&&mine){c9Msg('Your turn · tap a glowing card · 10s')}
 else c9Msg(v.msg);
 if(mine&&['bid','trump','single','play'].includes(v.phase)){const b=$('#c9Me .c9_tm');if(b){void b.offsetWidth;b.classList.add('on')}}
 if(v.phase==='wait')take=setTimeout(()=>{C9.take=true;c9Render()},1600);
 if(v.phase==='done'){const r=v.result,bt=rel(v.bidder)%2,who=names[Math.max(0,rel(v.single))];
  const head=r.single?(r.ok?who+' won all 8 tricks!':who+' lost a trick'):bt===0?(r.ok?'Your team made the bid!':'Your team missed the bid'):(r.ok?'Opponents made their bid':'Opponents missed their bid');
  take=setTimeout(()=>over(`<h3>${head}</h3><div class="c9_sc2"><div class="${bt===0?'w':''}"><em>Your team${!r.single&&bt===0?' · need '+r.target:''}</em><em>${C9.won[0]} pts</em></div><div class="${bt===1?'w':''}"><em>Opponents${!r.single&&bt===1?' · need '+r.target:''}</em><em>${C9.won[1]} pts</em></div><div><em>Game score</em><em>${c9GS[0]} : ${c9GS[1]}</em></div></div>`,'Next hand'),900)}
}

function hazari(v){
 const me=v.seat,abs=r=>(r+me)%4;
 if(kind!=='hazari'){kind='hazari';open('hazari');hzStop();hzGid++;HZ=null;$('#hzRe').style.display='none'}
 const names=[0,1,2,3].map(r=>r===0?'You':v.names[abs(r)]),obj=k=>({s:k[0],r:k[1],v:HZ_V(k[1]),id:k});
 const round=v.hand.slice().sort().join();
 if(v.phase==='arrange'){
  // keep what is already being arranged
  if(!HZ||shown!==round){shown=round;hzStop();rmC();hzGid++;const hand=hzSort(v.hand.map(obj));
   HZ={g:hzGid,names,av:[0,2,1,3],hands:[hand],arr:[],mine:[[],[],[],[]],tray:hand.slice(),act:0,phase:v.sent?'sent':'arrange',r:0,gain:[0,0,0,0],log:[],tt:0};
   hzScore=[0,1,2,3].map(r=>v.score[abs(r)]);hzSb();hzArrange();
   if(v.sent){$('#hzBot').innerHTML='';hzMsg('Waiting for the other players…')}
   else{$('#hzBot').innerHTML=`<i class="hz_tm"></i><button id="hzAuto">Auto arrange</button><button id="hzRs">Reset</button><button id="hzOk" class="go" disabled>Confirm</button>`;const t=$('#hzBot .hz_tm');void t.offsetWidth;t.classList.add('on');t.style.animationDuration=v.left+'s';hzMsg('Tap a group, then tap cards to put in it · '+v.left+'s')}}
  else if(v.sent&&HZ.phase==='arrange'){HZ.phase='sent';$('#hzBot').innerHTML='';hzMsg('Waiting for the other players…')}
  else if(!v.sent&&HZ.phase==='sent'){HZ.phase='arrange';shown='';hazari(v)}
  return}
 if(v.phase!=='done'||!v.arr||(HZ&&shown==='done'+round))return;
 shown='done'+round;hzStop();rmC();hzGid++;
 const gain=[0,1,2,3].map(r=>v.gain[abs(r)]),total=[0,1,2,3].map(r=>v.score[abs(r)]);
 HZ={g:hzGid,names,av:[0,2,1,3],hands:[v.hand.map(obj)],arr:[0,1,2,3].map(r=>v.arr[abs(r)].map(g=>g.map(obj))),mine:[[],[],[],[]],tray:[],act:0,phase:'reveal',r:0,gain:[0,0,0,0],log:[],tt:0};
 hzScore=total.map((t,i)=>t-gain[i]);$('#hzBot').innerHTML='';hzSb();hzMsg('Cards are revealed round by round');hzT(hzRound,900);
}
// the end of a deal: the room's own buttons instead of the practice ones
const hzDeal0=hzDeal;
hzDeal=()=>{
 // the score boxes must not count the deal twice once it is added to the total
 if(kind!=='hazari'){hzDeal0();HZ.gain=[0,0,0,0];hzSb();return}
 const got=HZ.gain.slice();HZ.phase='done';for(let i=0;i<4;i++)hzScore[i]+=got[i];HZ.gain=[0,0,0,0];hzSb();
 const mx=Math.max(...hzScore),end=mx>=1000,wi=hzScore.indexOf(mx),rows=[0,1,2,3].map(i=>({i,g:got[i],t:hzScore[i]})).sort((a,b)=>b.t-a.t);
 over(`<h3>${end?(wi===0?'You win the match!':HZ.names[wi]+' wins the match'):'Deal finished'}</h3><div class="hz_sc">${rows.map(x=>`<div class="${x.i===wi&&end?'w':''}"><em>${HZ.names[x.i]}</em><em>+${x.g} · ${x.t}</em></div>`).join('')}</div><div class="rm5t">First to 1000 points wins.</div>`,end?'New match':'Next deal')};

window.ctOnline=v=>{
 if(!v||v.error){seq=-1;busy=0;shown=v&&kind==='hazari'?'':shown;if(v&&v.error)toast(kind==='hazari'?'Hazari':'Card 29',v.error,'violet');return}
 if(v.seq===seq||!v.hand)return;seq=v.seq;busy=0;
 (v.kind==='c29'?c29:hazari)(v);
};
})();
