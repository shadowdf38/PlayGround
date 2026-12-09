(() => {
  const canvas = document.getElementById('canvas');
  const ctx = canvas.getContext('2d');
  const arena = document.getElementById('arena');
  const $ = id => document.getElementById(id);
  let w = 0, h = 0, dpr = 1;
  let playing = false, paused = false, gameOver = false;
  let score = 0, lives = 3, combo = 0, bestCombo = 0, catches = 0;
  let elapsed = 0, spawnTimer = 0, last = 0, basketX = .5;
  let orbs = [];

  function resize(){
    dpr = Math.min(window.devicePixelRatio || 1, 2);
    const r = arena.getBoundingClientRect(); w=r.width; h=r.height;
    canvas.width=Math.round(w*dpr); canvas.height=Math.round(h*dpr);
    canvas.style.width=w+'px'; canvas.style.height=h+'px'; ctx.setTransform(dpr,0,0,dpr,0,0);
  }
  window.addEventListener('resize',resize); resize();

  function hearts(){ $('lives').innerHTML=''; for(let i=0;i<3;i++){const s=document.createElement('span');s.className='life'+(i<lives?'':' empty');s.textContent='♥';$('lives').appendChild(s)} }
  function rank(){if(score>=500)return'أسطورة';if(score>=260)return'محترف';if(score>=120)return'مميز';return'مبتدئ'}
  function sync(){ $('score').textContent=score;$('rank').textContent=rank()+' • '+catches+' كنوز';hearts(); }

  function start(){
    orbs=[];score=0;lives=3;combo=0;bestCombo=0;catches=0;elapsed=0;spawnTimer=.2;basketX=.5;
    playing=true;paused=false;gameOver=false;$('startOverlay').classList.add('hidden');$('pauseOverlay').classList.add('hidden');$('gameOverOverlay').classList.add('hidden');sync();
  }
  function end(){playing=false;gameOver=true;$('finalScore').textContent=score;$('bestCombo').textContent=bestCombo+'×';$('gameOverOverlay').classList.remove('hidden')}
  function togglePause(){if(!playing)return;paused=!paused;$('pauseOverlay').classList.toggle('hidden',!paused)}
  $('startBtn').addEventListener('click',start);$('againBtn').addEventListener('click',start);$('pauseBtn').addEventListener('click',togglePause);$('resumeBtn').addEventListener('click',togglePause);

  function move(clientX){const r=arena.getBoundingClientRect();basketX=Math.max(.07,Math.min(.93,(clientX-r.left)/r.width))}
  arena.addEventListener('pointermove',e=>{if(e.pointerType==='mouse'||e.buttons)move(e.clientX)});
  arena.addEventListener('pointerdown',e=>move(e.clientX));
  window.addEventListener('keydown',e=>{if(e.key==='ArrowRight')basketX=Math.min(.93,basketX+.055);if(e.key==='ArrowLeft')basketX=Math.max(.07,basketX-.055);if(e.key===' '||e.key==='Escape')togglePause()});

  function spawn(){
    const bad=Math.random()<(elapsed>18?.28:.18);const points=bad?0:(Math.random()<.12?25:10);
    orbs.push({x:.08+Math.random*.84,y:-42,size:34+Math.random()*12,good:!bad,points,color:bad?'#ff5b45':(Math.random()<.5?'#ffd166':'#57e389'),speed:.08+Math.random*.1});
  }
  function flash(text,color='#57e389'){const f=$('flash');f.textContent=text;f.style.color=color;f.style.opacity=1;clearTimeout(f._timer);f._timer=setTimeout(()=>f.style.opacity=0,700)}

  function update(dt){
    if(!playing||paused||gameOver)return;
    elapsed+=dt;spawnTimer-=dt;const difficulty=Math.min(elapsed/30,1.5);
    if(spawnTimer<=0){spawn();spawnTimer=.72-difficulty*.32+Math.random*.24}
    const bw=Math.min(92,w*.18);const bx=basketX*w;
    for(let i=orbs.length-1;i>=0;i--){const o=orbs[i];o.y+=(.20+difficulty*.08+o.speed)*h*dt;
      const caught=o.y>h*.78&&o.y<h*.88&&o.x*w>bx-bw*.55&&o.x*w<bx+bw*.55;
      if(caught){orbs.splice(i,1);if(o.good){combo++;bestCombo=Math.max(bestCombo,combo);catches++;const bonus=Math.floor(combo/5)*2;score+=o.points+bonus;flash('+'+(o.points+bonus)+'  كومبو '+combo+'×')}else{combo=0;lives--;flash('خدعة! خسرت حياة','#ff5b45');sync()}}
      else if(o.y>h+50){orbs.splice(i,1);if(o.good){combo=0;lives--;flash('فاتك الكنز','#ffd166');sync()}}
    }sync();if(lives<=0){lives=0;sync();end()}
  }

  function draw(){
    ctx.clearRect(0,0,w,h);
    const grad=ctx.createLinearGradient(0,0,0,h);grad.addColorStop(0,'#18243d');grad.addColorStop(1,'#10172a');ctx.fillStyle=grad;ctx.fillRect(0,0,w,h);
    ctx.strokeStyle='rgba(255,255,255,.07)';ctx.lineWidth=1;const spacing=42,offset=(elapsed*18)%spacing;
    for(let y=offset;y<h;y+=spacing){ctx.beginPath();ctx.moveTo(0,y);ctx.lineTo(w,y);ctx.stroke()}for(let x=0;x<w;x+=spacing){ctx.beginPath();ctx.moveTo(x,0);ctx.lineTo(x,h);ctx.stroke()}
    ctx.fillStyle='rgba(255,91,69,.05)';ctx.beginPath();ctx.arc(w*.84,h*.18,150,0,Math.PI*2);ctx.fill();
    for(const o of orbs){const x=o.x*w;ctx.save();ctx.shadowColor=o.color;ctx.shadowBlur=14;const g=ctx.createRadialGradient(x-o.size*.2,o.y-o.size*.2,2,x,o.y,o.size*.7);g.addColorStop(0,'#fff');g.addColorStop(.35,o.color);g.addColorStop(1,o.color+'aa');ctx.fillStyle=g;ctx.beginPath();ctx.arc(x,o.y,o.size/2,0,Math.PI*2);ctx.fill();ctx.shadowBlur=0;ctx.fillStyle=o.good?'#714f00':'#fff';ctx.font='900 '+(o.size*.42)+'px Arial';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(o.good?'✦':'ϟ',x,o.y);ctx.restore()}
    const bw=Math.min(92,w*.18),bh=44,bx=basketX*w,by=h-22-bh;ctx.save();ctx.shadowColor='#57e38988';ctx.shadowBlur=18;const bg=ctx.createLinearGradient(bx-bw/2,0,bx+bw/2,0);bg.addColorStop(0,'#57e389');bg.addColorStop(1,'#20a76a');ctx.fillStyle=bg;ctx.beginPath();ctx.roundRect(bx-bw/2,by,bw,bh,[12,12,22,22]);ctx.fill();ctx.strokeStyle='#ffffffaa';ctx.lineWidth=2;ctx.stroke();ctx.shadowBlur=0;ctx.fillStyle='#fff';ctx.font='28px Arial';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText('◆',bx,by+bh/2);ctx.restore();
  }
  function loop(now){const dt=last?Math.min((now-last)/1000,.04):.016;last=now;update(dt);draw();requestAnimationFrame(loop)}
  hearts();sync();requestAnimationFrame(loop);
})();
