import displaySource from './display.glsl?raw';
import simulationSource from './simulation.glsl?raw';

// The reference's two-pass liquid shader, with a standalone WebGL2 runtime.
// See REFERENCE-NOTES.md for source attribution and local-use asset details.
export async function createBackground(canvas, reducedMotion) {
  const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' });
  if (!gl) return { setPaused() {}, available: false };
  const floatTargets = !!gl.getExtension('EXT_color_buffer_float');
  gl.getExtension('OES_texture_float_linear');
  const vertex = `#version 300 es
    precision highp float;
    in vec2 position;
    void main() { gl_Position = vec4(position, 0., 1.); }`;
  function shader(type, source) {
    const handle = gl.createShader(type);
    gl.shaderSource(handle, source); gl.compileShader(handle);
    if (!gl.getShaderParameter(handle, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(handle));
    return handle;
  }
  function program(source) {
    const handle = gl.createProgram();
    gl.attachShader(handle, shader(gl.VERTEX_SHADER, vertex));
    gl.attachShader(handle, shader(gl.FRAGMENT_SHADER, source));
    gl.linkProgram(handle);
    if (!gl.getProgramParameter(handle, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(handle));
    const uniforms = new Map();
    for (let i = 0; i < gl.getProgramParameter(handle, gl.ACTIVE_UNIFORMS); i++) {
      const info = gl.getActiveUniform(handle, i);
      uniforms.set(info.name.replace('[0]', ''), gl.getUniformLocation(handle, info.name));
    }
    return { handle, uniforms };
  }
  const sim = program(simulationSource), display = program(displaySource);
  const vao = gl.createVertexArray(); gl.bindVertexArray(vao);
  const vertices = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, vertices);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1,-1,3,-1,-1,3]), gl.STATIC_DRAW);
  for (const p of [sim, display]) {
    const location = gl.getAttribLocation(p.handle, 'position');
    gl.enableVertexAttribArray(location); gl.vertexAttribPointer(location,2,gl.FLOAT,false,0,0);
  }
  const f = (p,n,v) => gl.uniform1f(p.uniforms.get(n) ?? null,v);
  const v2 = (p,n,x,y) => gl.uniform2f(p.uniforms.get(n) ?? null,x,y);
  const v3 = (p,n,x,y,z) => gl.uniform3f(p.uniforms.get(n) ?? null,x,y,z);
  const v4 = (p,n,x,y,z,w) => gl.uniform4f(p.uniforms.get(n) ?? null,x,y,z,w);
  function bind(p,n,texture,unit) {
    gl.activeTexture(gl.TEXTURE0+unit);gl.bindTexture(gl.TEXTURE_2D,texture);
    gl.uniform1i(p.uniforms.get(n) ?? null,unit);
  }
  async function loadTexture(url) {
    const image = new Image(); image.src=url; await image.decode();
    const texture=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,texture);
    // Three.js TextureLoader flips images before uploading them.
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.REPEAT);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.REPEAT);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
    gl.generateMipmap(gl.TEXTURE_2D); return texture;
  }
  const [noise, fibers] = await Promise.all([
    loadTexture(`${import.meta.env.BASE_URL}textures/test-noise-5.png`),
    loadTexture(`${import.meta.env.BASE_URL}textures/test-noise-6.jpg`),
  ]);
  let width=0,height=0,ratio=1,targets=[],front=0,paused=reducedMotion;
  let mouse={x:innerWidth/2,y:innerHeight/2,px:innerWidth/2,py:innerHeight/2,last:-1000};
  let hold=0,holding=false,scrollEnergy=0,elapsed=0,lastTime=performance.now(),accumulator=0;
  let targetActive=0,targetLeaving=0,targetRect=[0,0,0,0],hoverTarget=null;
  const shocks=new Float32Array(16); for(let i=0;i<4;i++)shocks[i*4+2]=-100;
  let shockIndex=0,ready=true,needsFrame=true;
  function makeTarget() {
    const texture=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,texture);
    gl.texImage2D(gl.TEXTURE_2D,0,floatTargets?gl.RGBA16F:gl.RGBA,width,height,0,gl.RGBA,floatTargets?gl.HALF_FLOAT:gl.UNSIGNED_BYTE,null);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
    const framebuffer=gl.createFramebuffer();gl.bindFramebuffer(gl.FRAMEBUFFER,framebuffer);
    gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,texture,0);
    if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw new Error('Liquid framebuffer unavailable');
    gl.clearColor(0,0,0,0);gl.clear(gl.COLOR_BUFFER_BIT);return{texture,framebuffer};
  }
  function resize() {
    ratio=Math.min(devicePixelRatio||1,2);
    const w=Math.round(innerWidth*ratio),h=Math.round(innerHeight*ratio);
    if(w===width&&h===height)return;
    width=w;height=h;canvas.width=w;canvas.height=h;needsFrame=true;
    for(const t of targets){gl.deleteTexture(t.texture);gl.deleteFramebuffer(t.framebuffer)}
    targets=[makeTarget(),makeTarget()];front=0;
    gl.viewport(0,0,width,height);
  }
  resize();
  addEventListener('resize',resize,{passive:true});
  addEventListener('pointermove',e=>{
    if(e.pointerType==='touch')return;
    mouse.x=e.clientX;mouse.y=e.clientY;mouse.last=performance.now();
    const target=e.target.closest('h2,h3,.email-link');
    if(target!==hoverTarget){if(hoverTarget)targetLeaving=1;hoverTarget=target}
  },{passive:true});
  addEventListener('pointerdown',e=>{
    if(e.button!==0||e.pointerType==='touch'||e.target.closest('a,button,dialog'))return;
    holding=true;
    const base=(shockIndex++%4)*4;shocks[base]=e.clientX*ratio;shocks[base+1]=(innerHeight-e.clientY)*ratio;shocks[base+2]=elapsed;shocks[base+3]=1;
  });
  const release=()=>{holding=false};addEventListener('pointerup',release);addEventListener('pointercancel',release);addEventListener('blur',release);
  addEventListener('scroll',()=>{scrollEnergy=1},{passive:true});
  document.addEventListener('visibilitychange',()=>{lastTime=performance.now()});
  canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();ready=false;canvas.style.opacity='0'});
  function shared(p,time){
    f(p,'iTime',time);v3(p,'iResolution',width,height,1);
    gl.uniform4fv(p.uniforms.get('iShocks')??null,shocks);
    bind(p,'iShockFibers',fibers,2);
  }
  function frame(now) {
    const dt=Math.min((now-lastTime)/1000,1/30);lastTime=now;
    if(ready&&!document.hidden&&(!paused||needsFrame)){
      elapsed+=dt;accumulator=Math.min(accumulator+dt,4/120);
      hold+=(Number(holding)-hold)*Math.min(dt*5,1);
      targetActive+=(Number(!!hoverTarget)-targetActive)*Math.min(dt*30,1);
      targetLeaving*=Math.exp(-dt*5);scrollEnergy*=Math.exp(-dt*8);
      if(hoverTarget){const r=hoverTarget.getBoundingClientRect();targetRect=[r.left*ratio,(innerHeight-r.bottom)*ratio,r.width*ratio,r.height*.3*ratio]}
      const steps=Math.round(accumulator*120);accumulator-=steps/120;
      const active=now-mouse.last<50?1:0;
      for(let step=0;step<steps;step++){
        const p=sim;gl.useProgram(p.handle);shared(p,elapsed-(steps-step-1)/120);
        const t=(step+1)/steps;
        v4(p,'iMouse',(mouse.px+(mouse.x-mouse.px)*t)*ratio,(innerHeight-mouse.py-(mouse.y-mouse.py)*t)*ratio,active,0);
        v2(p,'iMousePrev',(mouse.px+(mouse.x-mouse.px)*step/steps)*ratio,(innerHeight-mouse.py-(mouse.y-mouse.py)*step/steps)*ratio);
        f(p,'iTimeDelta',1/120);f(p,'iPixelScale',ratio/2);
        v4(p,'iTargetRect',...targetRect);f(p,'iTargetActive',targetActive);f(p,'iTargetLeaving',targetLeaving);f(p,'iMouseStopped',active?0:1);f(p,'iScroll',scrollEnergy);
        // Same 3-second expo.inOut intro envelope as the reference.
        const progress=Math.min(elapsed/3,1);
        const intro=progress===1?0:1-(progress<.5?Math.pow(2,20*progress-10)/2:(2-Math.pow(2,-20*progress+10))/2);
        f(p,'iIntro',reducedMotion?0:intro);f(p,'iIntroTurbulence',1);f(p,'iIntroDistort',2.5);f(p,'iIntroScale',.01);f(p,'iIntroThreshold',.0245);f(p,'iIntroSpeed',.15);f(p,'iIntroBlobsRadius',1.3);
        bind(p,'iChannel0',noise,0);bind(p,'iChannel1',targets[front].texture,1);
        gl.bindFramebuffer(gl.FRAMEBUFFER,targets[1-front].framebuffer);gl.drawArrays(gl.TRIANGLES,0,3);front=1-front;
      }
      mouse.px=mouse.x;mouse.py=mouse.y;
      const p=display;gl.useProgram(p.handle);shared(p,elapsed);f(p,'iHold',hold);f(p,'iGlitch',0);f(p,'iGlitchColorAmt',.6);v3(p,'iGlitchColor',.5,.5,.5);
      bind(p,'iChannel0',targets[front].texture,0);bind(p,'iChannel1',fibers,1);
      gl.bindFramebuffer(gl.FRAMEBUFFER,null);gl.drawArrays(gl.TRIANGLES,0,3);needsFrame=false;
    }
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
  return {available:true,setPaused(value){paused=value;holding=false;lastTime=performance.now()}};
}
