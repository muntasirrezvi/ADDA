// Rang Cards played live with people: the same table as against the computer, but the cards,
// turns and rules come from the server. The app calls rcOnline(view) with what this player may see
// and receives the player's moves as messages. Added after the prototype's own script.
(function(){
let on=false,seq=-1,ended=false,busy=0;
const post=m=>window.AddaApp&&AddaApp.postMessage(JSON.stringify(m));
const play0=rcPlay,draw0=rcDrawOne,pass0=rcPass,start0=rcStart;
const send=m=>{if(Date.now()-busy<700)return;busy=Date.now();rcStop();RC.state='anim';rcMsg('…');post(m)};
rcPlay=(p,idx,color)=>{if(!on)return play0(p,idx,color);const k=RC.hands[0][idx];send({t:'play',card:{c:k.c,v:k.v},color:k.c==='w'?color:null})};
rcDrawOne=p=>{if(!on)return draw0(p);send({t:'draw'})};
rcPass=()=>{if(!on)return pass0();send({t:'pass'})};
rcStart=()=>{if(!on)return start0()};
window.rcOnline=v=>{
 if(!on){on=true;tgMode='friends';window.ADDA=null;go('rang');window.ADDA='rang';rcStop();rcGid++;RC=null;$('#rcRe').style.display='none'}
 if(!v||v.error){seq=-1;busy=0;if(v&&v.error){toast('Rang Cards',v.error,'violet')}return}
 if(v.seq===seq||!v.hand)return;seq=v.seq;busy=0;
 const me=v.seat,abs=r=>(r+me)%4,rel=p=>(p-me+4)%4,back={c:'w',v:'w'};
 const last=[0,1,2,3].map(r=>v.last[abs(r)]?Object.assign({},v.last[abs(r)]):null);
 const disc=Array(Math.max(0,v.disc-1)).fill(back);
 disc.push(v.pop!=null&&last[rel(v.pop)]?last[rel(v.pop)]:v.top);
 const hands=[0,1,2,3].map(r=>r===0?v.hand.map(k=>Object.assign({},k)):Array(v.counts[abs(r)]).fill(back));
 const names=[0,1,2,3].map(r=>r===0?'You':v.names[abs(r)]);
 const turn=rel(v.turn),done=v.winner!=null;
 if(document.querySelector('.rc_pk'))rmC();
 if(!RC){RC={g:rcGid,av:[0,2,1,3]};$('#rcMe').innerHTML=`${av(0,34)}<b>You</b><em class="rc_n" id="rcMyN">7</em><button class="rc_pass" id="rcPass">Pass</button><i class="rc_tm"></i>`}
 rcStop();
 Object.assign(RC,{hands,draw:Array(v.draw).fill(back),disc,cur:v.cur,dir:v.dir,turn,names,state:done?'anim':v.state,done,popP:v.pop!=null?rel(v.pop):-1,pend:-1,drewCard:null,last});
 if(v.state==='drewplay'&&v.drew){const h=RC.hands[0];for(let i=h.length-1;i>=0;i--)if(h[i].c===v.drew.c&&h[i].v===v.drew.v){RC.drewCard=h[i];break}}
 rcRender();
 if(done){const w=rel(v.winner),who=names[w];rcMsg(who+(w===0?' win!':' wins!'));
  if(!ended){ended=true;const rows=[0,1,2,3].map(r=>({r,n:v.counts[abs(r)],pt:v.points[abs(r)]})),tot=rows.reduce((a,x)=>a+x.pt,0);
   setTimeout(()=>{rmO(`<img class="rm5i" src="g/gm-winner.webp" alt=""><h3>${w===0?'You win!':who+' wins!'} +${tot} points</h3><div class="rc_sc">${rows.map(x=>`<div class="${x.r===w?'w':''}"><em>${names[x.r]}</em><em>${x.n} cards · ${x.pt} pts</em></div>`).join('')}</div><div class="rm5t">Points = cards left in others' hands (number = face value, Skip/Reverse/+2 = 20, Wild = 50).</div><div class="rm5c" style="grid-template-columns:1fr"><button id="rcLb" style="background:var(--gg);color:#231604;border:0">Close</button></div>`);$('#rcLb').onclick=()=>{rmC();post({t:'close'})}},900)}
  return}
 if(turn===0){rcMsg(v.state==='drewplay'?'Play the new card or pass · 10s':RC.hands[0].some(rcOk)?'Your turn · tap a glowing card · 10s':'No match · tap the pile to draw · 10s');rcTimer(()=>{})}
 else rcMsg(v.msg&&v.msg!=='Game started'?v.msg:names[turn]+' is playing…');
};
})();
