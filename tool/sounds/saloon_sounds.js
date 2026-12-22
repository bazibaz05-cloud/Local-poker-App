// Musiques et bruitages du design réaliste, écrits en notes et en
// oscillateurs (Web Audio), repris de la maquette. `render.mjs` en fait les
// fichiers de `assets/sounds/saloon/`.
//
// Les airs « classiques » sont dans le domaine public (Strauss, Holst, Grieg,
// chants traditionnels) ; tous les autres sont des compositions originales.
/* hauteur d'une note : A4 = 440 Hz */
const nf=n=>{const m=/^([A-G])(#?)(\d)$/.exec(n);return m?440*2**(({C:-9,D:-7,E:-5,F:-4,G:-2,A:0,B:2}[m[1]]+(m[2]?1:0))/12+(+m[3]-4)):0};
const voix=(str,u,t0,w,v,hold_=.88)=>{let t=t0;return str.trim().split(/\s+/).map(x=>{const[n,d]=x.split(':'),e=[t,nf(n),d*u*hold_,w,v];t+=d*u;return e}).filter(e=>e[1])};
const basse=(str,per,u,t0,v)=>{const o=[];let t=t0;for(const c of str.split(' ')){for(let i=0;i<per/2;i++)o.push([t+i*2*u,nf(c)*(i%2?2:1),u*1.7,'triangle',v]);t+=per*u}return o};
const caisse=(pat,u,t0,n,v)=>{const o=[];for(let k=0;k<n;k++)[...pat].forEach((c,i)=>c!=='.'&&o.push([t0+(k*pat.length+i)*u,0,c==='x'?.03:c==='o'?.12:.18,c==='O'?'kick':'noise',c==='x'?v*.5:v]));return o};
const chanson=(len,...v)=>({len,ev:v.flat().sort((a,b)=>a[0]-b[0])});
const SCN=7.4;
const MUS={
 /* Korobeïniki, chanson populaire russe du XIXe siècle : l'air de Tetris */
 radio:(()=>{const u=.1,A='E5:4 B4:2 C5:2 D5:4 C5:2 B4:2 A4:4 A4:2 C5:2 E5:4 D5:2 C5:2 B4:6 C5:2 D5:4 E5:4 C5:4 A4:4 A4:8 -:2 D5:4 F5:2 A5:4 G5:2 F5:2 E5:6 C5:2 E5:4 D5:2 C5:2 B4:4 B4:2 C5:2 D5:4 E5:4 C5:4 A4:4 A4:4 -:4',B='E5:8 C5:8 D5:8 B4:8 C5:8 A4:8 G#4:8 B4:8 E5:8 C5:8 D5:8 B4:8 C5:4 E5:4 A5:8 G#5:16',ba='E2 A2 G#2 A2 D2 C2 E2 A2',H=128*u;return chanson(H*3,voix(A,u,0,'square',.03),basse(ba,16,u,0,.07),voix(A,u,H,'square',.03),basse(ba,16,u,H,.07),caisse('x.x.o.x.',u,H,16,.02),voix(B,u,H*2,'square',.026,.96),basse('A2 E2 A2 E2 A2 E2 A2 E2',16,u,H*2,.06))})(),
 /* Drunken Sailor, chant de marins traditionnel */
 kraken:(()=>{const u=SCN/64,m='A4:2 A4:1 A4:1 A4:2 A4:1 A4:1 A4:2 D4:2 F4:2 A4:2 G4:2 G4:1 G4:1 G4:2 G4:1 G4:1 G4:2 C4:2 E4:2 G4:2 A4:2 A4:1 A4:1 A4:2 A4:1 A4:1 A4:2 B4:2 C5:2 D5:2 C5:2 A4:2 G4:2 E4:2 D4:4 D4:4';return chanson(SCN,voix(m,u,0,'square',.045),voix(m.replace(/([A-G]#?)(\d)/g,(_,a,b)=>a+(b-1)),u,0,'sawtooth',.018),basse('D2 D2 C2 C2 D2 D2 C2 D2',8,u,0,.1),caisse('O.x.o.x.',u,0,8,.05))})(),
 /* composition originale : arpège de synthé façon années 80 */
 fleur:(()=>{const u=SCN/64,a='A3:1 E4:1 A4:1 C5:1 B4:1 E4:1 G4:1 E4:1 ',f='F3:1 C4:1 F4:1 A4:1 E5:1 C4:1 A4:1 C4:1 ',d='D3:1 A3:1 D4:1 F4:1 E5:1 A3:1 C5:1 A3:1 ',e='E3:1 B3:1 E4:1 G#4:1 F5:1 B3:1 D5:1 B3:1 ';return chanson(SCN,voix(a+a+f+f+d+d+e+a,u,0,'sawtooth',.028),voix('A2:16 F2:16 D2:16 E2:8 A2:8',u,0,'sawtooth',.03,.98),voix('-:16 A5:12 G#5:4 F5:12 E5:4 D5:4 G#4:4 A4:8',u,0,'triangle',.05),caisse('O...o...',u,2*8*u,6,.06))})(),
 /* Richard Strauss, Ainsi parlait Zarathoustra (1896) */
 ovni:(()=>{const u=.1,t=[];[2.8,3,3.2,3.4,3.6,3.8,4,4.2].forEach((x,i)=>t.push([x+.15,nf(i%2?'G2':'C3'),.16,'triangle',.13]));return chanson(SCN,voix('C4:8 G4:8 C5:12 E5:2 D#5:14 C4:5 G4:5 C5:8 D#5:2 E5:10',u,0,'square',.045,.97),voix('C3:8 G3:8 C4:12 G4:2 G4:14 C3:5 G3:5 C4:8 G4:12',u,0,'sawtooth',.022,.97),voix('C2:28 C2:16 C2:18 C2:12',u,0,'triangle',.1,.98),t,[[6.4,nf('C3'),.16,'triangle',.13],[6.6,nf('G2'),.16,'triangle',.13],[6.8,nf('C3'),.5,'triangle',.14]])})(),
 /* Gustav Holst, Mars (1916) : le rythme à cinq temps */
 ver:(()=>{const b=SCN/20,o=[];for(let k=0;k<4;k++)for(const x of[0,1/3,2/3,1,2,3,3.5,4]){o.push([(k*5+x)*b,nf('G2'),.13,'triangle',.13],[(k*5+x)*b,0,.05,'noise',.02+k*.006])}return chanson(SCN,o,voix('-:2 G3:3 D4:3 C#4:7',b,0,'sawtooth',.045,.97),voix('-:10 G4:2 D5:2 C#5:4 -:0.5 G4:1.5',b,0,'square',.04,.95),voix('-:15 G2:5',b,0,'sawtooth',.03))})(),
 /* Edvard Grieg, Dans l'antre du roi de la montagne (1875), qui accélère */
 rex:(()=>{const m='B2:1 C#3:1 D3:1 E3:1 F#3:1 D3:1 F#3:2 F3:1 C#3:1 F3:2 E3:1 C3:1 E3:2 B2:1 C#3:1 D3:1 E3:1 F#3:1 D3:1 F#3:1 B3:1 A3:1 F#3:1 D3:1 F#3:1 A3:4',up=n=>m.replace(/([A-G]#?)(\d)/g,(_,a,b)=>a+(+b+n)),u=.13,v=.1,H=32*u;return chanson(SCN,voix(up(1),u,0,'square',.045,.5),basse('B1 B1 B1 D2',8,u,0,.09),voix(up(2),v,H,'square',.04,.6),voix(up(1),v,H,'sawtooth',.022,.6),basse('B1 B1 B1 D2',8,v,H,.12),caisse('O.o.',v,H,8,.06))})()};
/* compositions originales : l'ambiance d'un genre, sans reprendre de mélodie existante */
Object.assign(MUS,{
 /* aventure en mer, danse à 6/8 */
 kraken_o:(()=>{const u=SCN/48,m='E4:1 G4:1 B4:1 E5:2 D#5:1 B4:3 G4:3 C5:2 B4:1 A4:2 F#4:1 G4:1 A4:1 B4:1 E4:3 E5:2 F#5:1 G5:2 E5:1 D5:2 B4:1 G4:3 A4:1 C5:1 E5:1 D#5:1 C5:1 F#4:1 E5:2 B4:1 E4:3';return chanson(SCN,voix(m,u,0,'square',.045),voix(m.replace(/([A-G]#?)(\d)/g,(_,a,b)=>a+(b-1)),u,0,'sawtooth',.022),basse('E2 E2 A2 E2 E2 G2 B1 E2',6,u,0,.11),caisse('O.xo.x',u,0,8,.06))})(),
 /* signal venu d'ailleurs, avec son écho */
 ovni_o:(()=>{const m='D4:3 G#4:3 C5:6 B4:3 F4:9 D#4:3 A4:3 C#5:6 C5:3 F#4:9 D4:3 G#4:3 D5:6 C#5:12',o=[];for(let i=0;i<4;i++)o.push(voix(m,.1,i*.3,'triangle',.09*.5**i).filter(e=>e[0]+e[2]<SCN));return chanson(SCN,...o,voix('D2:24 D#2:24 D2:24',.1,0,'sawtooth',.03,.98),voix('-:20 A6:1 D7:1 G#6:1 -:21 A#6:1 D#7:1 A6:1 -:21 D7:1 G#6:1',.1,0,'square',.014))})(),
 /* mélopée du désert sur percussions */
 ver_o:(()=>{const u=SCN/64;return chanson(SCN,voix('-:8 A4:4 A#4:2 A4:2 G4:2 F#4:6 -:4 D#4:2 F#4:2 G4:4 F#4:2 D#4:2 D4:10 A4:2 C5:2 D5:10',u,0,'sawtooth',.05,.98),voix('D2:32 D2:32',u,0,'sawtooth',.03,.99),voix('A2:32 A2:32',u,0,'triangle',.06,.99),caisse('O..xo.x.O.o.x.o.',u,0,4,.07))})(),
 /* fanfare majestueuse et pas lourds */
 rex_o:(()=>{const u=SCN/64;return chanson(SCN,voix('G4:6 A4:2 C5:8 E5:6 D5:2 A4:8 F4:6 A4:2 D5:6 C5:2 B4:4 D5:4 G5:8',u,0,'square',.045,.97),voix('C3:16 A2:16 F2:16 G2:16',u,0,'triangle',.12,.98),voix('E3:16 C3:16 A3:16 B3:16',u,0,'sawtooth',.02,.98),voix('G3:16 E3:16 C4:16 D4:16',u,0,'sawtooth',.02,.98),caisse('O.......O...O.O.',u,0,4,.08))})(),
 /* salon de jeu rêveur : accords lents, basse ronde, mélodie flottante */
 salon:(()=>{const u=.178,m='G4:3 -:1 A#4:2 C5:4 -:2 D#5:4 D5:2 C5:2 G#4:6 -:2 F4:4 G4:6 D#4:2 C5:4 A#4:4 B4:3 D5:3 F5:4 D5:2 B4:4 C5:2 D#5:2 G5:6 F5:2 D#5:4 C5:3 G#4:3 D#5:6 C5:4 G#4:2 C5:2 D#5:4 G5:4 F5:4 D5:4 B4:4 G4:8',A=[['C3','D#3','G3','A#3'],['F3','G#3','C4','D#4'],['G#3','C4','D#4','G4'],['G3','B3','D4','F4']],o=[];for(let b=0;b<8;b++)A[b%4].forEach((n,i)=>{for(const[x,d]of[[0,5],[6,3],[10,5]])o.push([(b*16+x)*u+i*.012,nf(n),d*u,'triangle',.028])});
  return chanson(128*u,voix(m,u,0,'square',.03,.95),voix(m,u,.36,'square',.01,.9).filter(e=>e[0]+e[2]<128*u),o,voix('C2:6 C2:4 G2:4 C3:2 F2:6 F2:4 C2:4 F2:2 G#2:6 G#2:4 D#2:4 G#2:2 G2:6 G2:4 D2:4 G2:2 '.repeat(2),u,0,'triangle',.1),caisse('O.x.o.x.O.xxo.x.',u,0,8,.035))})()});
let bruit=null;
const note=(a,dst,[,f,d,w,v],t)=>{const k=a.createGain();k.connect(dst);k.gain.setValueAtTime(0,t);k.gain.linearRampToValueAtTime(v,t+.006);if(w==='noise'){if(!bruit||bruit.sampleRate!==a.sampleRate){bruit=a.createBuffer(1,a.sampleRate*.3,a.sampleRate);const b=bruit.getChannelData(0);for(let i=0;i<b.length;i++)b[i]=Math.random()*2-1}const s=a.createBufferSource();s.buffer=bruit;k.gain.exponentialRampToValueAtTime(.0004,t+d+.01);s.connect(k);s.start(t);s.stop(t+d+.02);return}
 const o=a.createOscillator();if(w==='kick'){o.type='sine';o.frequency.setValueAtTime(140,t);o.frequency.exponentialRampToValueAtTime(42,t+.12);k.gain.linearRampToValueAtTime(v*2,t+.008);k.gain.exponentialRampToValueAtTime(.0004,t+d)}else{o.type=w;o.frequency.setValueAtTime(f,t);k.gain.setValueAtTime(v,t+Math.max(.007,d*.6));k.gain.linearRampToValueAtTime(0,t+Math.max(.02,d))}o.connect(k);o.start(t);o.stop(t+d+.03)};
const souffle=a=>{if(!bruit||bruit.sampleRate!==a.sampleRate){bruit=a.createBuffer(1,a.sampleRate*.3,a.sampleRate);const b=bruit.getChannelData(0);for(let i=0;i<b.length;i++)b[i]=Math.random()*2-1}const s=a.createBufferSource();s.buffer=bruit;return s};
const frotte=(a,dst,t,d,f0,f1,q,v)=>{const s=souffle(a),f=a.createBiquadFilter(),k=a.createGain();f.type='bandpass';f.Q.value=q;f.frequency.setValueAtTime(f0,t);f.frequency.exponentialRampToValueAtTime(f1,t+d);k.gain.setValueAtTime(.0001,t);k.gain.linearRampToValueAtTime(v,t+d*.35);k.gain.linearRampToValueAtTime(0,t+d);s.connect(f);f.connect(k);k.connect(dst);s.start(t);s.stop(t+d)};
const tinte=(a,dst,t,f,d,v,w='sine')=>{const o=a.createOscillator(),k=a.createGain();o.type=w;o.frequency.value=f;k.gain.setValueAtTime(v,t);k.gain.exponentialRampToValueAtTime(.0004,t+d);o.connect(k);k.connect(dst);o.start(t);o.stop(t+d)};
const BRUITS={
 glisse:(a,dst,t,v,leve)=>leve?frotte(a,dst,t,.2,1300,4600,.9,.34*v):frotte(a,dst,t,.16,3800,1100,.9,.28*v),
 jeton:(a,dst,t,v,ton=0)=>{const f=2500*(1+ton*.35)*(.95+Math.random()*.1);tinte(a,dst,t,f,.05,.075*v,'triangle');tinte(a,dst,t,f*1.83,.035,.045*v);frotte(a,dst,t,.022,5200,3600,1.2,.3*v)},
 /* « ka » mécanique, puis « tching » brillant et pièces qui retombent */
 caisse:(a,dst,t,v)=>{frotte(a,dst,t,.035,1500,700,1.4,.8*v);tinte(a,dst,t,240,.06,.12*v,'square');frotte(a,dst,t+.075,.04,2600,1300,1.4,.7*v);
  for(const[f,d,g_]of[[2637,1.1,.085],[3951,.9,.06],[5274,.7,.04],[7040,.4,.022]]){tinte(a,dst,t+.15,f,d,g_*v);tinte(a,dst,t+.15,f*1.006,d*.8,g_*.6*v)}frotte(a,dst,t+.15,.05,7000,5200,.8,.35*v);
  for(let i=0;i<5;i++)tinte(a,dst,t+.38+i*.055+Math.random()*.02,3400+Math.random()*1800,.07,.022*v,'triangle')},
 /* deux coups de doigt sur le bois */
 poc:(a,dst,t,v,ec=.2)=>{for(const x of[0,ec]){const o=a.createOscillator(),k=a.createGain(),T_=t+x;o.frequency.setValueAtTime(x?250:290,T_);o.frequency.exponentialRampToValueAtTime(95,T_+.07);k.gain.setValueAtTime(.34*v,T_);k.gain.exponentialRampToValueAtTime(.0004,T_+.12);o.connect(k);k.connect(dst);o.start(T_);o.stop(T_+.13);frotte(a,dst,T_,.03,900,400,1.2,.5*v)}},
 /* chaque gorgée : une bulle grave qui remonte */
 gloup:(a,dst,t,v)=>{for(let i=0;i<4;i++){const T_=t+i*.29,o=a.createOscillator(),k=a.createGain(),b=1-i*.05;o.frequency.setValueAtTime(330*b,T_);o.frequency.exponentialRampToValueAtTime(125*b,T_+.07);o.frequency.exponentialRampToValueAtTime(430*b,T_+.17);k.gain.setValueAtTime(.0001,T_);k.gain.linearRampToValueAtTime(.2*v,T_+.03);k.gain.linearRampToValueAtTime(.05*v,T_+.09);k.gain.linearRampToValueAtTime(.17*v,T_+.13);k.gain.linearRampToValueAtTime(0,T_+.19);o.connect(k);k.connect(dst);o.start(T_);o.stop(T_+.2)}},
 rot:(a,dst,t,v)=>{const d=1.5,o=a.createOscillator(),m=a.createOscillator(),mk=a.createGain(),f=a.createBiquadFilter(),k=a.createGain();o.type='sawtooth';o.frequency.setValueAtTime(82,t);o.frequency.linearRampToValueAtTime(118,t+.25);o.frequency.linearRampToValueAtTime(58,t+d);m.type='square';m.frequency.setValueAtTime(27,t);m.frequency.linearRampToValueAtTime(15,t+d);mk.gain.value=16;m.connect(mk);mk.connect(o.frequency);f.type='lowpass';f.Q.value=5;f.frequency.setValueAtTime(380,t);f.frequency.linearRampToValueAtTime(950,t+.3);f.frequency.linearRampToValueAtTime(260,t+d);k.gain.setValueAtTime(.0001,t);k.gain.linearRampToValueAtTime(.2*v,t+.06);k.gain.setValueAtTime(.2*v,t+d*.7);k.gain.linearRampToValueAtTime(0,t+d);o.connect(f);f.connect(k);k.connect(dst);for(const n of[o,m]){n.start(t);n.stop(t+d)}},
 delire:(a,dst,t,v)=>{['C5','E5','G#5','C6','A#5','F#5','D5','G#5','C6','E6'].forEach((n,i)=>tinte(a,dst,t+i*.09,nf(n),.28,.045*v,'triangle'))},
 briquet:(a,dst,t,v)=>{frotte(a,dst,t,.03,3000,5000,1,.5*v);frotte(a,dst,t+.12,.05,2500,4200,1,.5*v);for(let i=0;i<9;i++)frotte(a,dst,t+.7+i*.1+Math.random()*.05,.015,3000,2200,2,.25*v)},
 expire:(a,dst,t,v)=>{frotte(a,dst,t,.28,900,1300,.7,.18*v);for(let i=1;i<6;i++)frotte(a,dst,t+i*.2,.28,1300-i*140,1100-i*140,.7,(.18-i*.024)*v)},
 tape:(a,dst,t,v,n=0)=>{tinte(a,dst,t,210+n*22,.05,.14*v,'triangle');frotte(a,dst,t,.02,1300,700,1,.35*v)},
 clap:(a,dst,t,v)=>{for(const x of[0,.011,.023])frotte(a,dst,t+x,.06,1500,1000,.7,.45*v)},
 choc:(a,dst,t,v)=>{const o=a.createOscillator(),k=a.createGain();o.frequency.setValueAtTime(130,t);o.frequency.exponentialRampToValueAtTime(38,t+.2);k.gain.setValueAtTime(.45*v,t);k.gain.exponentialRampToValueAtTime(.0004,t+.35);o.connect(k);k.connect(dst);o.start(t);o.stop(t+.36);frotte(a,dst,t,.05,700,250,.8,.6*v);for(let i=0;i<5;i++)tinte(a,dst,t+.08+i*.035,2300+i*260,.04,.04*v,'triangle')},
 vertige:(a,dst,t,v)=>{for(const q of[1,1.013]){const o=a.createOscillator(),k=a.createGain();o.frequency.setValueAtTime(420*q,t);for(let i=0;i<6;i++)o.frequency.linearRampToValueAtTime((i%2?430:250)*q*(1-i*.05),t+.5*(i+1));k.gain.setValueAtTime(.05*v,t);k.gain.linearRampToValueAtTime(0,t+3);o.connect(k);k.connect(dst);o.start(t);o.stop(t+3)}}};