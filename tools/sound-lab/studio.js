const $ = id => document.getElementById(id);
const rate = 48000;
const core = items.filter(item => !item.extra).length;
const takes = [];
let db, index = 0, busy = true, recorder, stream, frame, timeout;
let context, master, session = 0, cueTimer;
const active = new Set(), decoded = new Map();
const say = text => $('status').textContent = text;
const seconds = n => (n/rate).toFixed(2) + ' s';
const local = i => takes.filter(t => t.name === items[i].name);
const chosen = i => local(i).reduce((best,t) => !best || t.selected > best.selected ? t : best, null);
const samples = t => t.pcm.subarray(t.begin,t.end);
const peak = data => data.reduce((n,v) => Math.max(n,Math.abs(v)),0);

function database() {
  return new Promise((resolve,reject) => {
    const req = indexedDB.open('sidera-voice-studio',1);
    req.onupgradeneeded = () => req.result.createObjectStore('takes',{keyPath:'id'});
    req.onerror = () => reject(req.error);
    req.onsuccess = () => resolve(req.result);
  });
}

function transact(op, value) {
  return new Promise((resolve,reject) => {
    const tx = db.transaction('takes',op === 'getAll' ? 'readonly' : 'readwrite');
    const req = tx.objectStore('takes')[op](value);
    tx.oncomplete = () => resolve(req.result);
    tx.onabort = () => reject(tx.error);
  });
}

function warn() {
  $('persist').textContent = '本地存储不可用或空间不足，部分录音仅在当前页面。离开前请备份。';
}
async function save(t) {
  try { await transact('put',t); }
  catch { warn(); }
}
async function init() {
  try {
    db = await database();
    takes.push(...await transact('getAll'));
    takes.sort((a,b) => a.created-b.created);
  } catch { warn(); }
  index = Math.max(0,items.findIndex((_,i) => !chosen(i)));
  unlock();
  say('准备就绪');
}

function scope(data, live = false) {
  const canvas = $('meter'), pen = canvas.getContext('2d');
  const w = canvas.width, h = canvas.height;
  pen.clearRect(0,0,w,h);
  pen.fillStyle = '#243d58';
  pen.fillRect(0,h/2,w,2);
  if (!data) return;
  const max = Math.max(live ? .16 : .001,peak(data));
  pen.fillStyle = live ? '#ff908e' : '#7cebd2';
  for (let x=0; x<w; x+=6) {
    const part = data.subarray(Math.floor(data.length*x/w),Math.ceil(data.length*(x+6)/w));
    const v = peak(part)/max*(h/2-4);
    pen.fillRect(x,h/2-v,4,2*v+1);
  }
}

function lock() {
  busy = true;
  document.querySelectorAll('main button, main select, main input').forEach(el => el.disabled = true);
}
function unlock() {
  busy = false;
  document.querySelectorAll('main button, main select, main input').forEach(el => el.disabled = false);
  $('record').textContent = '● 开始录音';
  $('record').classList.remove('live');
  $('stop').textContent = '■ 停止';
  render();
}

function render() {
  const item = items[index], pick = chosen(index);
  const done = items.slice(0,core).filter((_,i) => chosen(i)).length;
  $('progress').textContent = '已录 ' + done + ' / ' + core;
  $('extras').textContent = '扩展 ' + (new Set(takes.map(t=>t.name)).size-done) + ' / ' + (items.length-core);
  $('topic').replaceChildren();
  let group;
  items.forEach((entry,i) => {
    if (group?.label !== entry.group) {
      group = document.createElement('optgroup');
      group.label = entry.group;
      $('topic').append(group);
    }
    group.append(new Option((chosen(i)?'✓ ':'') + String(i+1).padStart(2,'0')+'  '+entry.title,i));
  });
  $('topic').value = index;
  $('filename').textContent = item.group + '　/　' + item.name + '.wav';
  $('position').textContent = item.extra ? '独立配音' : (index+1)+' / '+core;
  $('prompt').textContent = '「'+item.line+'」';
  $('hint').textContent = item.sound;
  $('clock').textContent = pick ? seconds(pick.end-pick.begin) : '0.00 s';
  scope(pick && samples(pick));
  $('original').disabled = item.extra;
  $('todo').disabled = items.every((_,i)=>chosen(i));
  for (const id of ['review','export','all']) $(id).disabled = !takes.length;
  $('takes').replaceChildren();
  if (!pick) $('takes').innerHTML = '<p id="empty">还没有录音。可以先听原版，找一下节奏。</p>';
  local(index).forEach((t,n) => renderTake(t,n+1,t===pick));
  const filled = [0,1,2].filter(i=>chosen(i)).length;
  $('coverage').textContent = '核心配音 '+filled+' / 3。叠加时未录的动作只放音效，纯配音会跳过空位。';
  $('overlay').disabled = !filled;
  if (!filled) $('overlay').value = 'fx';
  updateOverlay();
}

function renderTake(t,n,picked) {
  const el = document.createElement('div');
  el.className = 'take'+(picked?' chosen':'');
  el.innerHTML = `<div class="line"><strong>第 ${n} 遍</strong><small>${seconds(t.end-t.begin)}</small>
    <button class="listen">▶ 回听</button><button class="use" aria-pressed="${picked}">${picked?'✓ 已选':'选用'}</button></div>
    <details><summary>剪首尾 · 下载 · 删除</summary>
    <label>起点 <span></span><input aria-label="起点" type="range" step="0.01" min="0"></label>
    <label>终点 <span></span><input aria-label="终点" type="range" step="0.01" min="0"></label>
    <div class="bar"><button class="reset">恢复原长</button><button class="wav">下载 WAV</button><button class="delete">删除</button></div>
    </details>`;
  const q = s => el.querySelector('.'+s);
  const [begin,end] = el.querySelectorAll('input'), labels = el.querySelectorAll('label span');
  function update() {
    begin.max = (t.end-2400)/rate;
    end.max = t.pcm.length/rate;
    end.min = (t.begin+2400)/rate;
    begin.value = t.begin/rate;
    end.value = t.end/rate;
    labels[0].textContent = seconds(t.begin);
    labels[1].textContent = seconds(t.end);
    el.querySelector('small').textContent = seconds(t.end-t.begin);
  }
  function trim(a,b) {
    stop();
    t.begin = a;
    t.end = b;
    update();
    scope(samples(t));
    $('clock').textContent = seconds(t.end-t.begin);
    save(t);
  }
  update();
  begin.oninput = () => trim(Math.min(t.end-2400,Math.round(+begin.value*rate)),t.end);
  end.oninput = () => trim(t.begin,Math.min(t.pcm.length,Math.round(+end.value*rate)));
  q('reset').onclick = () => trim(0,t.pcm.length);
  q('listen').onclick = () => play([{take:t,text:'第 '+n+' 遍'}]);
  q('use').onclick = () => {
    t.selected = Date.now();
    save(t);
    render();
    say('已选第 '+n+' 遍');
  };
  q('wav').onclick = () => download(t.name+'.wav',new Blob([wav(samples(t))],{type:'audio/wav'}));
  q('delete').onclick = async () => {
    if (!confirm('删除「'+items[index].title+'」第 '+n+' 遍？删除后无法恢复。')) return;
    stop();
    try { if (db) await transact('delete',t.id); }
    catch { say('删除失败，已保留录音'); return; }
    takes.splice(takes.indexOf(t),1);
    render();
    say('已删除这一遍');
  };
  $('takes').append(el);
}

function audio() {
  if (!context) {
    context = new (window.AudioContext || window.webkitAudioContext)();
    master = context.createGain();
    master.connect(context.destination);
  }
  master.gain.value = $('volume').value/100;
  return context.resume();
}

function stop(text = '已停止') {
  session++;
  clearTimeout(cueTimer);
  for (const source of active) source.stop();
  active.clear();
  document.querySelector('.playing')?.classList.remove('playing');
  say(text);
}
async function bufferFor(clip) {
  if (!decoded.has(clip)) {
    const bytes = Uint8Array.from(atob(clip.wav),c => c.charCodeAt(0));
    const data = await context.decodeAudioData(bytes.buffer);
    decoded.set(clip,data);
  }
  return decoded.get(clip);
}
function schedule(buffer,at,level) {
  const source = context.createBufferSource(), gain = context.createGain();
  source.buffer = buffer;
  gain.gain.value = level;
  source.connect(gain).connect(master);
  source.onended = () => active.delete(source);
  active.add(source);
  source.start(at);
}

async function play(steps) {
  if (busy) return;
  stop('准备播放…');
  const ticket = session;
  try {
    await audio();
    const queue = [];
    for (const step of steps) {
      const {take,clip} = step;
      if (!take && !clip) continue;
      const entry = {...step};
      if (clip) entry.fx = await bufferFor(clip);
      if (ticket !== session) return;
      if (take) {
        const pcm = samples(take);
        entry.voice = context.createBuffer(1,pcm.length,rate);
        entry.voice.copyToChannel(pcm,0);
        entry.level = Math.min(8,.53/Math.max(.001,peak(pcm)));
      }
      queue.push(entry);
    }
    if (!queue.length) return say('这几项还没有配音');
    let at = context.currentTime + .035;
    for (const entry of queue) {
      const {fx,voice,clip,level,lead,interval} = entry;
      entry.at = at;
      const shift = voice && fx ? Math.max(0,voice.duration-lead) : 0;
      if (voice) schedule(voice,at,level);
      if (fx) schedule(fx,at+shift,clip.matched*(voice ? .46 : 1));
      const tail = Math.max(voice?.duration || 0,shift+(fx?.duration || 0));
      at += interval && fx ? Math.max(interval+shift,(voice?.duration || 0)+.14) : tail+.26;
    }
    let i = 0;
    function tick() {
      if (ticket !== session) return;
      while (i<queue.length && queue[i].at<=context.currentTime) {
        const entry = queue[i++];
        say(entry.text);
        document.querySelector('.playing')?.classList.remove('playing');
        entry.button?.classList.add('playing');
        if (!$('studio').hidden) scope(entry.take ? samples(entry.take) : entry.fx.getChannelData(0));
      }
      if (i===queue.length && !active.size) return stop('播放完毕');
      cueTimer = setTimeout(tick,30);
    }
    tick();
  } catch { if (ticket === session) stop('播放失败，请重试'); }
}

async function addTake(blob) {
  if (!blob.size || blob.size > 24*1024*1024) throw Error('请选择 24 MB 以内的单条录音');
  const ctx = new (window.OfflineAudioContext || window.webkitOfflineAudioContext)(1,1,rate);
  const data = await ctx.decodeAudioData(await blob.arrayBuffer());
  if (data.duration>30) throw Error('请导入 30 秒以内的音频');
  if (data.duration<.06) throw Error('录音太短，请再录一次');
  const pcm = new Float32Array(data.length);
  for (let c=0;c<data.numberOfChannels;c++) {
    const src = data.getChannelData(c);
    for (let j=0;j<pcm.length;j++) pcm[j]+=src[j]/data.numberOfChannels;
  }
  const max = peak(pcm);
  const threshold = Math.max(.002,max*.018);
  const initial = pcm.findIndex(v => Math.abs(v)>threshold);
  let last = pcm.length-1;
  while (last>initial && Math.abs(pcm[last])<=threshold) last--;
  const now = Date.now();
  const take = {id:now+'-'+Math.random().toString(36).slice(2),created:now,selected:now,
    name:items[index].name,pcm,begin:Math.max(0,initial-3840),
    end:initial<0 ? pcm.length : Math.min(pcm.length,last+7200)};
  takes.push(take);
  await save(take);
  say(max<.015 ? '声音很轻，建议检查麦克风' : max>=.998 ? '电平偏高，试着离远一点' : '已加入第 '+local(index).length+' 遍');
}

async function finish(blob) {
  try { await addTake(blob); }
  catch(error) {
    say(error.name==='Error' ? error.message : '无法解码，请尝试 WAV 或 M4A');
    if (blob.size && recorder) {
      const ext = blob.type.includes('mp4') ? 'm4a' : blob.type.includes('ogg') ? 'ogg' : 'webm';
      const link = document.createElement('a');
      link.download = items[index].name+'.'+ext;
      link.href = URL.createObjectURL(blob);
      link.textContent = '下载本次原始录音';
      $('persist').append(link);
    }
  } finally {
    recorder = null;
    unlock();
  }
}

function release() {
  clearTimeout(timeout);
  cancelAnimationFrame(frame);
  stream?.getTracks().forEach(track => track.stop());
  stream = null;
}
function endRecording() {
  if (!recorder || recorder.state==='inactive') return;
  $('record').disabled = true;
  say('正在保存…');
  recorder.stop();
  release();
}

let requesting = false;
async function record() {
  if (busy) return endRecording();
  if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder) {
    say('请用系统浏览器打开，或导入录音');
    return;
  }
  stop('请允许使用麦克风');
  const ticket = session;
  lock();
  requesting = true;
  try {
    await audio();
    if (ticket!==session) return;
    const input = await navigator.mediaDevices.getUserMedia({
      audio:{channelCount:1,echoCancellation:false,autoGainControl:false,noiseSuppression:false}
    });
    if (ticket!==session || document.hidden) {
      input.getTracks().forEach(track=>track.stop());
      if (ticket===session) unlock();
      return;
    }
    stream = input;
    const analyser = context.createAnalyser();
    analyser.fftSize = 2048;
    const data = new Float32Array(analyser.fftSize);
    context.createMediaStreamSource(stream).connect(analyser);
    const chunks = [];
    recorder = new MediaRecorder(stream);
    recorder.ondataavailable = e => { if (e.data.size) chunks.push(e.data); };
    recorder.onstop = () => {
      release();
      finish(new Blob(chunks,{type:chunks[0]?.type || recorder.mimeType}));
    };
    recorder.onerror = () => { release(); say('录音中断，请检查设备'); };
    recorder.start();
    $('record').disabled = false;
    $('record').textContent = '■ 结束保存';
    $('record').classList.add('live');
    $('stop').textContent = '■ 结束';
    say('录音中 · '+items[index].title);
    const start = performance.now();
    function draw() {
      analyser.getFloatTimeDomainData(data);
      scope(data,true);
      $('clock').textContent = ((performance.now()-start)/1000).toFixed(1)+' / 12 s';
      frame = requestAnimationFrame(draw);
    }
    draw();
    timeout = setTimeout(endRecording,12000);
  } catch (e) {
    if (ticket!==session) return;
    release();
    recorder = null;
    unlock();
    say(e.name==='NotAllowedError' ? '麦克风未获授权，可改用导入音频' : '无法使用麦克风，请检查设备或导入');
  } finally {
    if (ticket===session) requesting = false;
  }
}

function halt() {
  if (requesting) {
    requesting = false;
    stop('已取消录音');
    release();
    unlock();
  } else if (busy) endRecording();
  else stop();
}
$('stop').onclick = halt;
$('record').onclick = record;
$('import').onclick = () => {stop('请选择单条录音');$('file').click();};
$('file').onchange = e => {
  const file = e.target.files[0];
  e.target.value = '';
  if (!file || busy) return;
  lock();
  say('正在读取音频…');
  finish(file);
};
$('volume').oninput = () => {
  if (master) master.gain.setTargetAtTime($('volume').value/100,context.currentTime,.01);
};
document.addEventListener('keydown',e => {if (e.key==='Escape') halt();});
document.addEventListener('visibilitychange',() => {if (document.hidden) halt();});
window.addEventListener('pagehide',halt);
window.addEventListener('beforeunload',e => {
  if (recorder || $('persist').textContent) { e.preventDefault(); e.returnValue=''; }
});

function move(i) {
  stop('准备就绪');
  index = (i+items.length)%items.length;
  render();
}
$('prev').onclick = () => move(index-1);
$('next').onclick = () => move(index+1);
$('topic').onchange = e => move(+e.target.value);
$('todo').onclick = () => {
  for (let n=1; n<=items.length; n++) {
    const i = (index+n)%items.length;
    if (!chosen(i)) return move(i);
  }
};
$('original').onclick = () => {
  const item = items[index];
  play([{clip:item.reference || rows[0].clips[index],text:'原版 · '+item.title}]);
};
$('review').onclick = () => play(items.map((item,i)=>({take:chosen(i),text:item.title})));

function tab(compare) {
  stop('准备就绪');
  $('studio').hidden = compare;
  $('compare').hidden = !compare;
  $('studioTab').setAttribute('aria-pressed',!compare);
  $('compareTab').setAttribute('aria-pressed',compare);
  render();
}
$('studioTab').onclick = () => tab(false);
$('compareTab').onclick = () => tab(true);

function sequence(r,only) {
  const row = rows[r], mode = $('overlay').value;
  const buttons = $('sets').children[r].querySelectorAll('.bar button');
  return row.clips.map((clip,i) => ({
    button:buttons[i],text:row.key+' '+row.title+' · '+clip.label,
    clip:mode==='voice' ? null : clip, take:mode==='fx' ? null : chosen(i),
    interval:only==null && i<2 ? row.clips[i+1].at-clip.at : 0,lead:[.37,.13,.11][i]
  })).filter((_,i)=>only==null || only===i);
}
rows.forEach((row,r) => {
  const box = document.createElement('section');
  box.className = 'panel deck';
  box.style.setProperty('--accent',['#ffd897','#78e7db','#83bcff','#d4acff'][r]);
  box.innerHTML = `<div class="line"><h2>${row.key}　${row.title}</h2>
    ${r ? '<button class="pair">A → '+row.key+'</button>' : ''}
    <button class="full">▶ 整套</button></div><div class="bar"></div>`;
  box.querySelector('.full').onclick = () => play(sequence(r));
  if (r) box.querySelector('.pair').onclick = () => play([...sequence(0),...sequence(r)]);
  row.clips.forEach((clip,i) => {
    const btn = document.createElement('button');
    btn.textContent = '▶ '+clip.label;
    btn.onclick = () => play(sequence(r,i));
    box.querySelector('.bar').append(btn);
  });
  $('sets').append(box);
  if (r) {
    const a = document.createElement('a');
    a.href = row.url; a.rel = 'noreferrer'; a.target = '_blank';
    a.textContent = row.key+' '+row.title+' · '+row.author;
    $('credits').append(a,document.createElement('br'));
  }
});
$('series').onclick = () => play(rows.flatMap((_,r)=>sequence(r)));
function updateOverlay() {
  const voiceOnly = $('overlay').value==='voice';
  $('series').disabled = voiceOnly;
  document.querySelectorAll('.pair').forEach(btn=>btn.disabled=voiceOnly);
}
$('overlay').onchange = () => {
  stop('准备就绪');
  updateOverlay();
};

// WAV 与无压缩 ZIP 都在当前页面生成，录音和所选遍次不经过网络。
const utf8 = text => new TextEncoder().encode(text);
function wav(pcm) {
  const out = new Uint8Array(44+2*pcm.length), v = new DataView(out.buffer);
  out.set(utf8('RIFF'));
  v.setUint32(4,out.length-8,true);
  out.set(utf8('WAVEfmt '),8);
  v.setUint32(16,16,true);
  v.setUint16(20,1,true);
  v.setUint16(22,1,true);
  v.setUint32(24,rate,true);
  v.setUint32(28,rate*2,true);
  v.setUint16(32,2,true);
  v.setUint16(34,16,true);
  out.set(utf8('data'),36);
  v.setUint32(40,out.length-44,true);
  for (let i=0;i<pcm.length;i++) v.setInt16(44+2*i,Math.round(Math.max(-1,Math.min(1,pcm[i]))*32767),true);
  return out;
}

const crcTable = Uint32Array.from({length:256},(_,n)=>{
  for (let i=0;i<8;i++) n = (n>>>1)^((n&1)?0xedb88320:0);
  return n;
});
function zipped(files) {
  const body = [], directory = [];
  let offset = 0, length = 0;
  for (const [path,data] of files) {
    const name = utf8(path), head = new Uint8Array(30+name.length), h = new DataView(head.buffer);
    let crc = 0xffffffff;
    for (const byte of data) crc = (crc>>>8)^crcTable[(crc^byte)&255];
    h.setUint32(0,0x04034b50,true);
    h.setUint16(4,20,true);
    h.setUint16(6,0x800,true);
    h.setUint16(12,33,true);
    h.setUint32(14,~crc,true);
    h.setUint32(18,data.length,true);
    h.setUint32(22,data.length,true);
    h.setUint16(26,name.length,true);
    head.set(name,30);
    body.push(head,data);
    const record = new Uint8Array(46+name.length), v = new DataView(record.buffer);
    v.setUint32(0,0x02014b50,true);
    v.setUint16(4,20,true);
    record.set(head.subarray(4,30),6);
    v.setUint32(42,offset,true);
    record.set(name,46);
    directory.push(record);
    offset += head.length+data.length;
    length += record.length;
  }
  const tail = new DataView(new ArrayBuffer(22));
  tail.setUint32(0,0x06054b50,true);
  tail.setUint16(8,directory.length,true);
  tail.setUint16(10,directory.length,true);
  tail.setUint32(12,length,true);
  tail.setUint32(16,offset,true);
  return new Blob([...body,...directory,tail],{type:'application/zip'});
}

function download(name,blob) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name;
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(()=>URL.revokeObjectURL(a.href),60000);
  say('请在下载中检查 '+name);
}
function pack(all) {
  stop('准备导出…');
  const files = [], manifest = [];
  items.forEach((item,i) => {
    const pick = chosen(i);
    local(i).forEach((t,n)=>{
      if (!all && t!==pick) return;
      const folder = item.extra ? 'extra/' : 'sound/';
      const path = folder+item.name+(all?'-'+(n+1):'')+'.wav';
      files.push([path,wav(all?t.pcm:samples(t))]);
      manifest.push({path,title:item.title,selected:t===pick,created:t.created,
        begin:all?t.begin:0,end:all?t.end:t.end-t.begin});
    });
  });
  if (!files.length) return say('还没有可导出的录音');
  files.push(['takes.json',utf8(JSON.stringify({rate,files:manifest},null,2))]);
  download(all?'sidera-all-takes.zip':'sidera-voice.zip',zipped(files));
}
$('export').onclick = () => pack(false);
$('all').onclick = () => pack(true);
lock();
init();
