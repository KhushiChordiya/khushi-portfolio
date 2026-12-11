import './style.css';
import { createBackground } from './background.js';

const reduced = matchMedia('(prefers-reduced-motion: reduce)');
let paused = reduced.matches;
let background;
const motionButton = document.querySelector('#motion-toggle');
const activeAnimations = new Set();
function updateMotion() {
  document.body.classList.toggle('paused', paused);
  motionButton.setAttribute('aria-pressed', String(paused));
  motionButton.innerHTML = paused ? 'RESUME MOTION <span>▷</span>' : 'PAUSE MOTION <span>Ⅱ</span>';
  for (const animation of activeAnimations) paused ? animation.pause() : animation.play();
  background?.setPaused(paused);
}
createBackground(document.querySelector('#liquid'), reduced.matches)
  .then(effect => {
    background = effect;
    effect.setPaused(paused);
    document.body.classList.toggle('has-liquid', effect.available);
  })
  .catch(error => console.warn('Liquid effect unavailable.', error));
updateMotion();
motionButton.addEventListener('click', () => { paused = !paused; updateMotion(); });
reduced.addEventListener('change', e => {
  paused = e.matches;
  if (e.matches) {
    for (const animation of activeAnimations) animation.finish();
    document.querySelectorAll('.text-motion').forEach(el => el.classList.add('text-entered'));
  }
  updateMotion();
});

// Stagger live text at word level, with individual letters for display headings.
// Everything stays readable without JavaScript or with reduced motion enabled.
const textSelector = 'h1,h2,h3,h4,p,.section-top,.hero-meta,.hero-location,.project-count,.project-info>.mono,.tags>span,footer>span,.contact-links>a,.journey-label>.mono,.hero-foot>a,.header a,.mobile-nav a,.score,.entry .mono,.community-row>.mono,.achievements .mono,.hero-foot>.interaction-hint';
function prepareText(root = document) {
  const targets = [...root.querySelectorAll(textSelector)].filter(el =>
    !el.closest('svg') && !el.matches('.wordmark') && !el.classList.contains('text-motion') &&
    !el.parentElement.closest('.text-motion'));
  const observer = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      const element = entry.target;
      element.classList.add('text-entered');
      const pieces = [...element.querySelectorAll('.text-piece')];
      if (!paused && !reduced.matches) pieces.forEach((piece, index) => {
        const animation = piece.animate([
          { opacity: 0, transform: 'translate3d(0, .8em, 0) rotate(2deg)', filter: 'blur(4px)' },
          { opacity: 1, transform: 'translate3d(0, 0, 0) rotate(0deg)', filter: 'blur(0px)' }
        ], { duration: element.matches('h1,h2') ? 900 : 650, delay: Math.min(index * (element.matches('h1,h2') ? 24 : 20), 420), easing: 'cubic-bezier(.16,1,.3,1)', fill: 'backwards' });
        activeAnimations.add(animation);
        animation.onfinish = () => { activeAnimations.delete(animation); animation.cancel(); };
      });
      observer.unobserve(element);
    }
  }, { threshold: .08 });
  for (const element of targets) {
    element.classList.add('text-motion');
    const isHeading = element.matches('h1,h2,h3');
    if (isHeading) element.setAttribute('aria-label', element.innerText.replace(/\s+/g, ' ').trim());
    const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
    const nodes = []; while (walker.nextNode()) nodes.push(walker.currentNode);
    for (const node of nodes) {
      if (node.parentElement.closest('time,.name-star,.small-star,[aria-hidden="true"]')) continue;
      const fragment = document.createDocumentFragment();
      for (const word of node.textContent.split(/(\s+)/)) {
        if (!word || /^\s+$/.test(word)) { fragment.append(document.createTextNode(word)); continue; }
        const wrapper = document.createElement('span'); wrapper.className = 'text-word';
        for (const part of isHeading ? [...word] : [word]) {
          const piece = document.createElement('span'); piece.className = 'text-piece'; piece.textContent = part; if (isHeading) piece.setAttribute('aria-hidden', 'true'); wrapper.append(piece);
        }
        fragment.append(wrapper);
      }
      node.replaceWith(fragment);
    }
    observer.observe(element);
  }
}
document.fonts.ready.then(() => prepareText());

function clock(){const time=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Kolkata',hour:'2-digit',minute:'2-digit',hour12:false}).format(new Date());document.querySelectorAll('.local-time').forEach(el=>{el.textContent=time;el.dateTime=new Date().toISOString()})}
clock();setInterval(clock,30000);document.querySelector('#year').textContent=new Date().getFullYear();
let scrollQueued=false;addEventListener('scroll',()=>{if(scrollQueued)return;scrollQueued=true;requestAnimationFrame(()=>{const max=document.documentElement.scrollHeight-innerHeight;document.querySelector('.scroll-progress').style.transform=`scaleX(${max?scrollY/max:0})`;scrollQueued=false})},{passive:true});
const menu=document.querySelector('.menu-toggle'), mobileNav=document.querySelector('#mobile-nav');
function closeMenu(){menu.setAttribute('aria-expanded','false');mobileNav.classList.remove('open');mobileNav.inert=true}
menu.addEventListener('click',()=>{const open=menu.getAttribute('aria-expanded')!=='true';menu.setAttribute('aria-expanded',String(open));mobileNav.classList.toggle('open',open);mobileNav.inert=!open});
mobileNav.querySelectorAll('a').forEach(a=>a.addEventListener('click',closeMenu));
addEventListener('keydown',e=>{if(e.key==='Escape')closeMenu()});
addEventListener('resize',()=>{if(innerWidth>600)closeMenu()},{passive:true});

for(const link of document.querySelectorAll('.roll>span')){link.dataset.label=link.textContent;link.parentElement.setAttribute('aria-label',link.textContent.trim())}
document.querySelector('#copy-email').addEventListener('click',async()=>{
 const status=document.querySelector('.copy-status');
 try{await navigator.clipboard.writeText('khushichordiya30@gmail.com');status.textContent='COPIED!'}
 catch{status.textContent='khushichordiya30@gmail.com'}
 setTimeout(()=>{status.textContent=''},4000);
});
const details={
 genui:{eyebrow:'01 / AI-POWERED WEB APPLICATION',title:'GenUI',lead:'Ask a question. Build a dashboard.',description:'GenUI turns natural-language prompts into interactive, customizable analytics dashboards with charts and KPI cards. It connects Google Sheets and PostgreSQL data sources, validates data with schemas, and supports conversational refinement.',sections:[['THE IDEA','Make data exploration feel like a conversation. A user describes the view they need, then refines the dashboard through follow-up prompts.'],['HOW IT WORKS','Connect a Google Sheet or PostgreSQL source → describe the analytics you need → generate charts and KPI cards → refine the dashboard conversationally.'],['BUILT WITH','Next.js, React and TypeScript power the application. Recharts renders visualizations, Zod handles schema-based validation, Supabase and PostgreSQL support the data layer, and Google Sheets API and NVIDIA AI APIs connect data and AI capabilities.']],tags:['Next.js','React','TypeScript','Recharts','Zod','PostgreSQL','Supabase','Google Sheets API','NVIDIA AI APIs'],note:'The portfolio preview is an illustrative interface with sample numbers. It is not a live dashboard or a screenshot of the application.'},
 flc:{eyebrow:'02 / HARDWARE · GROUP PROJECT · SEPT–OCT 2024',title:'Fast Light Communication',lead:'A connection you can see.',description:'An Arduino-based Li-Fi communication system that transmits text and audio through visible light, enabling real-time communication between two devices.',sections:[['THE IDEA','Explore visible light as a medium for sending information between devices. This group project brings communication concepts into a working hardware system.'],['HOW IT WORKS','A transmitting device encodes text or audio into light signals. A receiving device detects those signals and reconstructs the information, creating a real-time connection between two devices.'],['BUILT WITH','Arduino Uno and C++. Developed as a group project between September and October 2024.']],tags:['Arduino Uno','C++','Li-Fi','Visible light communication','Text & audio'],note:'The portfolio graphic is a conceptual illustration of the communication link, not a photograph of the hardware.'}
};
const dialog=document.querySelector('#project-dialog');let opener;
for(const button of document.querySelectorAll('[data-project]'))button.addEventListener('click',()=>{
 const p=details[button.dataset.project];opener=button;
 document.querySelector('#dialog-content').innerHTML=`<span class="mono">${p.eyebrow}</span><h2 id="dialog-title">${p.title}</h2><p class="dialog-lead">${p.lead}</p><p>${p.description}</p>${p.sections.map(([title,copy])=>`<h3>${title}</h3><p>${copy}</p>`).join('')}<div class="tags">${p.tags.map(tag=>`<span>${tag}</span>`).join('')}</div><a class="text-link" href="https://github.com/khushichordiya" target="_blank" rel="noopener noreferrer">Visit my GitHub profile ↗</a><p class="dialog-note">${p.note}</p>`;
 dialog.showModal();document.body.classList.add('modal-open');dialog.scrollTop=0;prepareText(dialog);
});
const closeDialog=()=>dialog.close();document.querySelector('.dialog-close').addEventListener('click',closeDialog);
dialog.addEventListener('click',e=>{if(e.target===dialog){const r=dialog.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)closeDialog()}});
dialog.addEventListener('close',()=>{document.body.classList.remove('modal-open');opener?.focus({preventScroll:true})});
