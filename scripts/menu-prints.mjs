// Original spot illustrations. Run with Node, librsvg and cwebp from the repo root.
// Only transparent ink is baked into the print. Paper, lettering and glasses remain live.
import { execFileSync } from 'node:child_process'

function plate(name, w, h, draw) {
  let seed = 1812
  const rand = () => (seed = seed * 16807 % 2147483647) / 2147483647
  let svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${w*4}" height="${h*4}" viewBox="0 0 ${w} ${h}">`
  const add = s => svg += s
  const path = (color,d,a=1) => add(`<path fill="#${color}" opacity="${a}" d="${d}"/>`)
  const line = (color,d,t=.65,a=1) => add(`<path fill="none" stroke="#${color}" stroke-width="${t}" opacity="${a}" d="${d}"/>`)
  const circle = (color,x,y,r,a=1) => add(`<circle fill="#${color}" cx="${x}" cy="${y}" r="${r}" opacity="${a}"/>`)
  const group = (transform,fn) => { add(`<g transform="${transform}">`); fn(); add('</g>') }
  draw({rand, path, line, circle, group})
  const png = execFileSync('rsvg-convert', [], { input: svg + '</svg>', maxBuffer: 4e6 })
  execFileSync('cwebp', ['-quiet','-q','93','-o',`Kit/Sources/Ink/Resources/Coast/menu-${name}.webp`,'--','-'], { input: png })
}

for (const [name,deep,leaf,sea,far,sun,roof,light] of [
  ['cove','163f41','598359','318b93','79b6ac','f7af3c','d4502c','fff1c9'],
  ['dusk','39324f','865061','70678c','dd9581','ef6441','b23831','ffe7ae'],
  ['moon','367083','65958d','335772','616790','fcd889','ef9961','ffe5ad'],
]) plate(name,440,164,({rand,path,line,circle,group}) => {
  const night = name === 'moon'
  const x = night ? 286 : name === 'dusk' ? 158 : 274
  if (night) {
    path(sun,'M296 84a16 16 0 1 1-18-22a16 16 0 0 0 18 22')
    for (let i=0;i<44;i++) circle(light,rand()*440,rand()*74,rand()*.9,.7)
  } else {
    circle(sun,x,80,19)
    for(let i=0;i<42;i++) group(`translate(${x} 80) rotate(${i*360/42})`,()=>line(sun,'M21 0h'+(i%2?4:8),.53,.8))
  }
  path(far,'M0 66Q58 63 94 83L130 78L154 89L180 84L221 97L257 90L267 91L302 78L318 80L355 58L397 65L440 56V104H0Z',.65)
  path(sea,'M0 68Q42 72 86 87L108 86L152 99H245L278 91L311 89L354 72L404 64L440 50V110H0Z',.78)
  path(sea,'M0 98H440V139L388 141L401 144L283 143L299 145L139 144L83 149L95 145L0 147Z')
  for(let i=0;i<320;i++){
    const y=99+rand()*55, u=rand()*440
    line(Math.abs(u-x)<(y-94)*.57?sun:rand()<.72?light:deep,`M${u} ${y}l${2+rand()*24} ${rand()-.5}`,rand()*1.55+.18,.25+rand()*.7)
  }
  path(deep,'M440 20L421 46L407 49L385 72L369 68L343 92L319 100L327 103L308 106L381 111L440 129Z')
  for(const [u,y,h] of [[422,69,54],[411,77,43],[437,59,51],[376,87,36],[368,88,29],[351,99,24]]){
    group(`translate(${u} ${y}) scale(${h/50})`,()=>{
      path(deep,'M0 0C-8 -8 -3 -44 1 -50C2 -43 10 -9 0 0')
      path(leaf,'M0 0Q-6 -11 1 -50L1 -32L-1 -27L1 -28L-2 -17L0 -19Z')
    })
  }
  for(const [u,y,w,h] of [[386,57,15,26],[403,69,16,23],[371,76,20,17],[358,85,13,13],[392,83,22,16],[345,93,17,10],[421,76,19,26],[379,91,14,13]]){
    group(`translate(${u} ${y})`,()=>{
      path(night?far:light,`M0 0h${w}v${h}H0Z`)
      path(roof,`M-2 0L${w*.54} -5L${w+1} 0Z`)
      path(deep,`M${w*.65} 0H${w}V${h}H${w*.65}Z`,.48)
      for(let j=3;j<h-3;j+=7) for(const i of [2,w*.4]) path(night?light:deep,`M${i} ${j}h2v4h-2Z`)
    })
  }
  path(leaf,'M440 98L410 96L384 104L355 103L329 110L379 112L369 115L407 118L398 122L440 138Z')
  for(let i=0;i<105;i++) {
    const u=rand()*96
    line(rand()<.55?deep:light,`M${345+u} ${106+rand()*u*.16}l${rand()*9} -2`,.75,.6)
  }
  for(const [u,y,s] of [[200,125,1],[239,111,.47],[116,115,.39]]){
    group(`translate(${u} ${y}) scale(${s})`,()=>{
      path(light,'M0 -32L-13 -4H0ZM2 -26V-4L10 -6Z')
      path(roof,'M0 -32L-6 -30L0 -28Z')
      path(deep,'M-15 -2L13 -3L8 1H-11Z')
      line(light,'M-25 3H8M-9 5h19M-6 8h7',1)
    })
  }
  for(const [u,y,s] of [[108,61,.9],[126,58,.5],[114,70,.4],[312,53,.75],[328,44,.45]]){
    group(`translate(${u} ${y}) scale(${s})`,()=>path(night?light:deep,'M-9 -2Q-4 -3 0 0Q2 -5 9 -6Q3 -4 0 3Q-4 -1 -9 -2'))
  }
  // A branch, seen close to the window
  line(deep,'M-5 12Q35 19 69 5M9 14Q12 77 -4 113M15 59L53 79',3.3)
  for(const [u,y,a,s] of [[4,76,61,1.45],[8,76,105,1.5],[22,69,35,1.2],[18,63,-52,1.2],[8,44,16,1.1],[5,31,118,1.3],[11,29,-12,1.3],[30,17,36,1],[38,14,0,.91],[48,10,36,.69],[24,17,-19,.92],[48,76,-25,.72],[0,125,8,1.25],[6,124,-32,1.4]]){
    group(`translate(${u} ${y}) rotate(${a}) scale(${s})`,()=>{
      path(deep,'M0 0Q9 -17 41 -3Q17 10 0 0')
      path(leaf,'M0 0Q10 -13 41 -3Q16 -5 0 0')
      line(light,'M0 0Q14 -4 34 -3',.48)
      for(let j=5;j<26;j+=4) line(light,`M${j} -2l6 -4`,.32,.55)
    })
  }
  for(const [u,y,r] of [[32,48,16],[56,86,13],[14,100,18]]){
    circle(roof,u,y,r)
    circle(sun,u-2,y-2,r*.84)
    for(let j=0;j<70;j++){
      const a=rand()*6.28, t=Math.sqrt(rand())*r*.89
      circle(a<2?roof:light,u+Math.cos(a)*t,y+Math.sin(a)*t,.22+rand()*.6,.8)
    }
    path(deep,`M${u} ${y-r+1}l-5 -1l4 3l3 -2l5 0l-6 -2l-2 -4Z`)
  }
  for(let i=0;i<3400;i++)circle(light,rand()*440,102+rand()*42,rand()*.54,.37)
})

plate('orbit',180,180,({rand,path,line,circle,group})=>{
  const gold='b98b45'
  for(const r of [64,69,84]) line(gold,`M${90-r} 90a${r} ${r} 0 1 1 ${2*r} 0a${r} ${r} 0 1 1 -${2*r} 0`,.54,.8)
  for(let i=0;i<120;i++) group(`translate(90 90) rotate(${i*3})`,()=>{
    line(gold,'M70 0h'+(i%10===0?18:i%5===0?10:4),.6)
    if(i%15===0)path(gold,'M79 0Q84 -1 84 -4Q84 -1 89 0Q84 1 84 4Q84 1 79 0')
    else if(rand()<.4)circle(gold,79,0,.78)
  })
})

// Corner woodcut, printed again upside down at the other end of the page.
plate('flower',120,120,({path,line,group,circle,rand})=>{
  const stem='546143', vein='f1c985', rust='a5482e'
  line(stem,'M8 116C19 90 10 43 73 20Q91 11 116 15M20 76Q22 51 9 23M53 30Q86 30 94 56',1.5)
  for (const [x,y,a,s] of [[14,98,-100,.7],[16,86,-24,.89],[17,62,-108,.84],[21,49,-76,.86],[28,52,-8,.65],[43,35,-72,.82],[58,26,-31,1],[65,29,29,.86],[82,36,-18,.78],[88,15,5,.7],[18,91,-41,1.14],[66,29,73,.54]]) {
    group(`translate(${x} ${y}) rotate(${a}) scale(${s})`,()=>{
      path(stem,'M0 0C16 -9 21 -5 40 -2C24 0 22 11 0 0')
      line(vein,'M0 0L37 -2',.6)
      for (let i=5;i<27;i+=2.7) line(vein,`M${i+3} -4l-3 3l4 3`,.38,.8)
    })
  }
  for(const [x,y,s] of [[34,69,.87],[51,46,.55],[28,25,.54],[57,22,1],[96,46,.67],[104,14,.41]]) {
    group(`translate(${x} ${y}) scale(${s})`,()=>{
      for(let i=0;i<7;i++)group(`rotate(${i*51.4+rand()*5})`,()=>{
        const petal='M0 0C-8 -7 -7 -17 -2 -15Q0 -13 2 -16C9 -14 7 -6 0 0'
        path(i%2?'f4ae86':'ffe0ab',petal)
        line(rust,petal,.75)
        for(let j=-3;j<=3;j++)line(rust,`M0 0Q${j*1.8} -7 ${j} ${-7-rand()*6}`,.44)
      })
      circle(rust,0,0,4)
      for(let j=0;j<12;j++)circle(vein,rand()*6-3,rand()*6-3,.69)
    })
  }
})

// The waterline returns below the imprint. Leave the middle open for the signature.
for (const [name,deep,sea,far,foam] of [
  ['cove','163f41','318b93','79b6ac','fff1c9'],
  ['dusk','39324f','70678c','dd9581','ffe7ae'],
  ['moon','335772','367083','65958d','fcd889'],
]) plate('tide-'+name,440,80,({path,line,rand})=>{
  const ripples = (color,base,amplitude,phase) => {
    const y = x => base + amplitude * Math.sin(x / 56 + phase) + 2*Math.cos(x/18)
    let band = 'M0 80'
    for(let x=0;x<=440;x+=2) band += `L${x} ${y(x)}`
    path(color,band+'L440 80Z')
    for(let i=0;i<260;i++){
      const x = rand()*440, v = y(x) + rand()*16
      line(foam,`M${x} ${v}l${2+rand()*16} ${rand()*1.7-.85}`,.3+rand()*.8,.2+rand()*.6)
    }
  }
  ripples(far,41,9,-2.1)
  ripples(sea,55,7,1.2)
  ripples(deep,71,7,-.3)
  for(const x of [32,62,349,380,401]){
    const y=rand()*12+11
    path(sea,`M${x} ${y}q6 -2 9 1q3 -6 10 -5q-7 2 -9 8q-6 -5 -10 -4`)
  }
})

// A small brass sun for text-led editions.
plate('crest',156,62,({line,path,group})=>{
  const gold='b08a45'
  for(let i=0;i<=32;i++) group(`translate(78 40) rotate(${i*180/32})`,()=>{
    line(gold,'M-19 0h'+(i%2?-8:i%4?-13:-18),.84)
  })
  path(gold,'M62 41a16 16 0 0 1 32 0Z',.74)
  for(let i=0;i<4;i++){
    const start=i*16+4
    line(gold,`M${start} ${44+4*i}h${156-start*2}`,i===0?1:.6)
  }
})
