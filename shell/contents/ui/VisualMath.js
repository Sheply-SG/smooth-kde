.pragma library
// GPL-3.0-compatible adaptation of Smooth 0.7.1 shapes::color and motion::Spring.
// Original upstream shapes/motion are MIT/Apache-2.0; see upstream/NOTICE.md.
function clamp(x,a,b){return Math.max(a,Math.min(b,x))}
function rgb(c){return [c.r,c.g,c.b]}
function mix(a,b,t){return a.map((v,i)=>v+(b[i]-v)*t)}
function luminance(c){const f=v=>v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4);return .2126*f(c[0])+.7152*f(c[1])+.0722*f(c[2])}
function contrast(a,b){const x=luminance(a),y=luminance(b);return (Math.max(x,y)+.05)/(Math.min(x,y)+.05)}
function hsl(c){
 const [r,g,b]=c,mx=Math.max(r,g,b),mn=Math.min(r,g,b),l=(mx+mn)/2,d=mx-mn
 if(d<1e-5)return [0,0,l]
 const s=d/Math.max(1e-5,1-Math.abs(2*l-1))
 let h=mx===r?((g-b)/d+6)%6:mx===g?(b-r)/d+2:(r-g)/d+4
 return [h*60,Math.min(1,s),l]
}
function fromHsl(h,s,l){
 const c=(1-Math.abs(2*l-1))*s,p=((h%360)+360)%360/60,x=c*(1-Math.abs(p%2-1)),m=l-c/2
 const a=p<1?[c,x,0]:p<2?[x,c,0]:p<3?[0,c,x]:p<4?[0,x,c]:p<5?[x,0,c]:[c,0,x]
 return a.map(v=>v+m)
}
function readable(c){
 const dark=[19/255,19/255,24/255]
 for(let i=0;i<16&&contrast(c,dark)<5;i++)c=mix(c,[1,1,1],.08)
 return c
}
function vivid(c){const p=hsl(c);return readable(fromHsl(p[0],clamp(p[1],.55,.85),clamp(p[2],.58,.68)))}
function themedAccent(c,light){let a=rgb(c);if(light){for(let i=0;i<60&&contrast(a,[1,1,1])<4.5;i++)a=mix(a,[0,0,0],.06)}return qt(a,1)}
function qt(c,a){return Qt.rgba(clamp(c[0],0,1),clamp(c[1],0,1),clamp(c[2],0,1),clamp(a,0,1))}
function hex(c){return "#"+rgb(c).map(x=>("0"+Math.round(clamp(x,0,1)*255).toString(16)).slice(-2)).join("")}
// Exact upstream 36-bin weighted hue estimator, including grey rejection and neighbour smoothing.
function wallpaperAccent(data){
 let w=[],s=[];for(let i=0;i<36;i++){w.push(0);s.push([0,0,0])}
 let n=0
 for(let i=0;i+3<data.length;i+=4){if(data[i+3]<=128)continue
  const c=[data[i]/255,data[i+1]/255,data[i+2]/255],p=hsl(c);n++
  const k=p[1]*Math.pow(1-Math.abs(2*p[2]-1),.7);if(k<.06)continue
  const j=Math.floor(p[0]/10)%36;w[j]+=k;for(let k2=0;k2<3;k2++)s[j][k2]+=c[k2]*k
 }
 const smooth=i=>w[i]+.6*(w[(i+1)%36]+w[(i+35)%36]);let best=0
 for(let i=1;i<36;i++)if(smooth(i)>=smooth(best))best=i
 if(!n||w[best]<n*.004||w[best]===0)return null
 return vivid(s[best].map(x=>x/w[best]))
}
function glass(accent,strength,light,solid){
 const h=hsl(rgb(accent))[0],k=clamp(strength,.3,.95)
 if(!light){const base=fromHsl(h,.16,.075),deep=fromHsl(h,.20,.055),opaque=fromHsl(h,.10,.09)
  return {top:qt(solid?opaque:base,solid?1:k),bottom:qt(solid?opaque:deep,solid?1:Math.min(k+.08,.97)),rimTop:Qt.rgba(1,1,1,.16),rimBottom:Qt.rgba(1,1,1,.048),solid:qt(opaque,1)}
 }
 const strength2=1-(1-k)*.62, base=fromHsl(h,.30,.97),end=mix(base,fromHsl(h,.35,.9),.6),opaque=fromHsl(h,.16,.95)
 return {top:qt(solid?opaque:base,solid?1:strength2),bottom:qt(solid?opaque:end,solid?1:Math.min(strength2+.06,.97)),rimTop:Qt.rgba(1,1,1,.7),rimBottom:Qt.rgba(1,1,1,.21),solid:qt(opaque,1)}
}
// Optional visual preferences. Defaults keep the previous port's exact pixels.
function cornerFactor(value){return Number.isFinite(value)?clamp(value,0,100)/100:1}
function shadowFactor(value){return Number.isFinite(value)?clamp(value,0,100)/100:0}
function borderMode(value){return ["normal","clear","off"].includes(value)?value:"normal"}
function rimColors(glass,mode,light){
 mode=borderMode(mode)
 if(mode==="normal")return {top:glass.rimTop,bottom:glass.rimBottom}
 if(mode==="off")return {top:Qt.rgba(0,0,0,0),bottom:Qt.rgba(0,0,0,0)}
 const c=light?0:1,a=light?.30:.45
 return {top:Qt.rgba(c,c,c,a),bottom:Qt.rgba(c,c,c,a*.6)}
}
// Approximate the original 14 low-alpha rings with 3 static rounded shapes.
// Match cumulative centre alpha, avoid any ShaderEffectSource/capture or blur.
function shadowLayer(value,light){
 const s=shadowFactor(value),original=light?.007:.018
 return 1-Math.pow(1-original*s,14/3)
}
// Position/velocity of a zero-initial-velocity spring (0 -> 1).
function springSample(w,z,t){
 if(t<=0)return [0,0]
 if(Math.abs(z-1)<.001){const c=-w,e=Math.exp(-w*t);return [1+(-1+c*t)*e,(c-w*(-1+c*t))*e]}
 const wd=w*Math.sqrt(1-z*z),e=Math.exp(-z*w*t),d=-1,b=z*w*d/wd,s=Math.sin(wd*t),c=Math.cos(wd*t),x=e*(d*c+b*s)
 return [1+x,-z*w*x+e*wd*(b*c-d*s)]
}
// Qt's cubic easing follows the original spring by piecewise Hermite interpolation;
// final point is exactly (1,1), so no leaked animation value.
function springBezier(w,z,durationMs){
 const t=durationMs/1000,n=8,out=[]
 for(let i=0;i<n;i++){
   const a=i/n,b=(i+1)/n,dt=(b-a)*t,p=springSample(w,z,a*t),q=springSample(w,z,b*t)
   if(i===n-1){q[0]=1;q[1]=0}
   out.push(a+(b-a)/3,p[0]+p[1]*dt/3,b-(b-a)/3,q[0]-q[1]*dt/3,b,q[0])
 }
 return out
}
function roundedPath(ctx,x,y,w,h,r){
 r=Math.max(0,Math.min(r,w/2,h/2));ctx.beginPath()
 ctx.moveTo(x+r,y);ctx.lineTo(x+w-r,y);ctx.quadraticCurveTo(x+w,y,x+w,y+r);ctx.lineTo(x+w,y+h-r);ctx.quadraticCurveTo(x+w,y+h,x+w-r,y+h);ctx.lineTo(x+r,y+h);ctx.quadraticCurveTo(x,y+h,x,y+h-r);ctx.lineTo(x,y+r);ctx.quadraticCurveTo(x,y,x+r,y);ctx.closePath()
}
