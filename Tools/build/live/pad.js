'use strict';
const $ = sel => document.querySelector(sel);
const view = $('canvas'), ctx = view.getContext('2d', {alpha:false}), form = $('form');
const buttonMap = [0,1,2,3,9,10,-1,-1,4,6,7,8,11,12,13,14,5];
const keys = {Enter:0,Space:0,Backspace:1,KeyC:1,KeyR:2,KeyE:3,KeyF:3,KeyP:6,ShiftLeft:7,
              KeyQ:8,KeyZ:9,KeyV:10,ArrowUp:11,ArrowDown:12,ArrowLeft:13,ArrowRight:14};
const held = new Set();
let socket, decoder, audio, audioTime, lastSend, previous, timer, ready=false, hadPad=false;
function clearPad() {
  held.clear(); previous=null;
  if (ready && socket.readyState===1) socket.send(new Uint8Array(1));
}
function sample() {
  if (!ready || socket.readyState!==1) return;
  const p = Array.from(navigator.getGamepads?.() || []).find(x => x && x.connected && x.mapping==='standard');
  if (!!p!==hadPad || !previous) {
    if (!p && hadPad) clearPad();
    hadPad=!!p;
    $('#state').textContent=p?'Controller verbunden':'Controller aktivieren · Taste drücken';
    $('footer').classList.toggle('notice',!p);
  }
  if (document.hidden || !document.hasFocus()) {clearPad(); return;}
  let bits=0;
  if (p) buttonMap.forEach((id,i)=>{ if(id>=0 && p.buttons[i]?.pressed) bits|=1<<id; });
  for (const code of held) if (code in keys) bits |= 1<<keys[code];
  const data=new Int8Array(8);
  data[0]=bits; data[1]=bits>>8;
  const inputs=[+held.has('KeyD')-held.has('KeyA'), +held.has('KeyS')-held.has('KeyW'),
                +held.has('KeyL')-held.has('KeyJ'), +held.has('KeyK')-held.has('KeyI'),
                +held.has('KeyU'), +held.has('KeyO')];
  inputs.forEach((key,i)=>{
    const v=key || (i<4?p?.axes[i]:p?.buttons[i+2]?.value) || 0;
    data[2+i]=Math.round(Math.max(-1,Math.min(1,v))*127);
  });
  const now=performance.now();
  if (!previous || now-lastSend>=250 || data.some((v,i)=>v!==previous[i])) {
    socket.send(data); previous=data; lastSend=now;
  }
}
function stream(event) {
  if (event.data==='ok') {
    ready=true; previous=null; $('main').hidden=true; view.hidden=false; $('footer').hidden=false;
    $('input').value=''; document.activeElement?.blur(); timer=setInterval(sample,16); sample(); return;
  }
  const bytes=new Uint8Array(event.data);
  if (bytes[0]===65) {
    if (!audio || audio.state!=='running' || document.hidden) return;
    const pcm=new Int16Array(event.data.slice(1));
    const buffer=audio.createBuffer(1,pcm.length,24000), channel=buffer.getChannelData(0);
    for(let i=0;i<pcm.length;i++) channel[i]=pcm[i]/32768;
    const source=audio.createBufferSource(); source.buffer=buffer; source.connect(audio.destination);
    if (audioTime<audio.currentTime || audioTime>audio.currentTime+.18) audioTime=audio.currentTime+.04;
    source.start(audioTime); audioTime+=buffer.duration;
  } else if (decoder.state==='configured') {
    decoder.decode(new EncodedVideoChunk({type:bytes[0]===75?'key':'delta',timestamp:Math.round(performance.now()*1000),data:bytes.subarray(1)}));
  }
}
form.onsubmit=async ev=>{
  ev.preventDefault(); $('form button').disabled=true; $('#error').textContent='Verbindung wird aufgebaut …';
  try {
    audio=new AudioContext({latencyHint:'interactive'}); audioTime=0; await audio.resume();
    decoder=new VideoDecoder({output:frame=>{ctx.drawImage(frame,0,0);frame.close();},error:()=>socket?.close(4005)});
    decoder.configure({codec:'avc1.42c01f',optimizeForLatency:true,hardwareAcceleration:'no-preference'});
    socket=new WebSocket('wss://'+location.host+'/spiel'); socket.binaryType='arraybuffer';
    socket.onopen=()=>socket.send($('input').value.trim()); socket.onmessage=stream;
    socket.onclose=ev=>{
      ready=false; held.clear(); clearInterval(timer); audio.close(); if(decoder.state!=='closed')decoder.close();
      if(document.fullscreenElement) document.exitFullscreen();
      ctx.clearRect(0,0,1280,720); $('main').hidden=false; view.hidden=true; $('footer').hidden=true;
      $('form button').disabled=false;
      $('#error').textContent=({1000:'Verbindung getrennt.',4001:'Zugangscode prüfen.',4002:'Spiel bereits belegt.',4005:'Bitte aktuelles Chrome oder Edge mit H.264 verwenden.'})[ev.code]||'Verbindung unterbrochen. Bitte erneut verbinden.';
    };
  } catch(e) { $('form button').disabled=false; $('#error').textContent='Bitte Chrome oder Edge mit H.264 am PC verwenden.'; }
};
addEventListener('keydown',e=>{ if(ready && !e.ctrlKey && !e.metaKey && !e.altKey && e.target.tagName!=='BUTTON') {
  if(e.code in keys) e.preventDefault(); held.add(e.code); sample();
}});
addEventListener('keyup',e=>{held.delete(e.code);sample();});
addEventListener('blur',clearPad); addEventListener('pagehide',()=>socket?.close(1000));
$('#full').onclick=()=>{ $('#full').blur();view.requestFullscreen(); };
$('#end').onclick=()=>socket?.close(1000);
