"use strict";
/* A small 3D engine in plain WebGL 2: soft shadows, metal and rough surfaces, corner shading, glow. No library.
   Everything is drawn from shapes made here, so there are no model files to load. */
window.W3 = (() => {
  const clamp = (v, a = 0, b = 1) => Math.min(Math.max(v, a), b), mix = (a, b, t) => a + (b - a) * t;
  const smooth = (v, a = 0, b = 1) => { v = clamp((v - a) / (b - a)); return v * v * (3 - 2 * v); };
  const V = {
    add: (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]], sub: (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]],
    mul: (a, s) => [a[0] * s, a[1] * s, a[2] * s], dot: (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2],
    cross: (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]],
    len: (a) => Math.hypot(a[0], a[1], a[2]), norm: (a) => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; },
    mix: (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)],
  };
  // Matrices, column by column.
  const mul = (a, b) => { const o = new Float32Array(16); for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]; return o; };
  const at = (x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0, s = 1) => {
    const [cx, sx, cy, sy, cz, sz] = [Math.cos(rx), Math.sin(rx), Math.cos(ry), Math.sin(ry), Math.cos(rz), Math.sin(rz)];
    return new Float32Array([(cy * cz) * s, (cy * sz) * s, -sy * s, 0, (sx * sy * cz - cx * sz) * s, (sx * sy * sz + cx * cz) * s, sx * cy * s, 0, (cx * sy * cz + sx * sz) * s, (cx * sy * sz - sx * cz) * s, cx * cy * s, 0, x, y, z, 1]);
  };
  const point = (m, p) => [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13], m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]];
  const turn = (m, p) => [m[0] * p[0] + m[4] * p[1] + m[8] * p[2], m[1] * p[0] + m[5] * p[1] + m[9] * p[2], m[2] * p[0] + m[6] * p[1] + m[10] * p[2]];
  const look = (eye, to, up = [0, 1, 0]) => { const z = V.norm(V.sub(eye, to)), x = V.norm(V.cross(up, z)), y = V.cross(z, x); return new Float32Array([x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, -V.dot(x, eye), -V.dot(y, eye), -V.dot(z, eye), 1]); };
  const lens = (fov, aspect, n, f, sx = 0, sy = 0) => { const t = 1 / Math.tan(fov / 2); return new Float32Array([t / aspect, 0, 0, 0, 0, t, 0, 0, -sx, -sy, (f + n) / (n - f), -1, 0, 0, 2 * f * n / (n - f), 0]); };
  const flat = (w, h, n, f) => new Float32Array([1 / w, 0, 0, 0, 0, 1 / h, 0, 0, 0, 0, -2 / (f - n), 0, 0, 0, -(f + n) / (f - n), 1]);
  // Colours are written as usual (#rrggbb) and used as light.
  const lin = (h) => [1, 3, 5].map((i) => { const c = parseInt(h.slice(i, i + 2), 16) / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; });
  const mat = (hex, rough = 0.6, metal = 0, glow = 0) => ({ c: lin(hex), k: [rough, metal, glow] });

  // ---------- Shapes. A vertex is place 3, normal 3, colour 3, kind 3 (rough, metal, glow), picture 2.
  class Shape {
    constructor() { this.v = []; this.i = []; }
    get n() { return this.v.length / 14; }
    put(p, n, m, uv = [0, 0], T) { if (T) { p = point(T, p); n = V.norm(turn(T, n)); } this.v.push(...p, ...n, ...m.c, ...m.k, ...uv); }
    grid(rows, cols, start, close) { for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) { const a = start + r * (cols + 1) + c, b = a + cols + 1; close ? this.i.push(a, a + 1, b, a + 1, b + 1, b) : this.i.push(a, b, a + 1, a + 1, b, b + 1); } }
    box(w, h, d, b, m, T, round = 3) {
      const H = [w / 2, h / 2, d / 2]; b = Math.min(b, ...H) || 0.0001; const s = b > 0.0002 ? round : 0;
      const steps = (e) => { const o = []; for (let i = 0; i <= s; i++) o.push(-e + b * (1 - Math.cos(i / Math.max(s, 1) * Math.PI / 2)) * (s ? 1 : 0)); return s ? [...o, ...o.map((x) => -x).reverse()] : [-e, e]; };
      for (let ax = 0; ax < 3; ax++) for (const sg of [-1, 1]) {
        const u = (ax + 1) % 3, w2 = (ax + 2) % 3, U = steps(H[u]), W = steps(H[w2]), start = this.n;
        for (const y of W) for (const x of U) {
          const p = [0, 0, 0]; p[ax] = sg * H[ax]; p[u] = x; p[w2] = y;
          const q = p.map((c, i) => clamp(c, -(H[i] - b), H[i] - b)), n = V.norm(V.sub(p, q));
          this.put(s ? V.add(q, V.mul(n, b)) : p, s ? n : [0, 1, 2].map((i) => i === ax ? sg : 0), m, [x / w + 0.5, y / h + 0.5], T);
        }
        this.grid(W.length - 1, U.length - 1, start, sg > 0);
      }
      return this;
    }
    // A profile of [radius, height] turned round the upright axis. Corners sharper than 40° stay sharp.
    lathe(pts, m, T, seg = 40) {
      const nor = []; for (let i = 0; i < pts.length - 1; i++) nor.push(V.norm([pts[i + 1][1] - pts[i][1], pts[i][0] - pts[i + 1][0], 0]));
      for (let i = 0; i < pts.length - 1; i++) {
        const pick = (j) => nor[j] && V.dot(nor[j], nor[i]) > 0.76 ? V.norm(V.add(nor[j], nor[i])) : nor[i], ends = [pick(i - 1), pick(i + 1)], start = this.n;
        for (let e = 0; e < 2; e++) for (let s = 0; s <= seg; s++) { const a = s / seg * Math.PI * 2, [r, y] = pts[i + e], n = ends[e]; this.put([Math.cos(a) * r, y, Math.sin(a) * r], [Math.cos(a) * n[0], n[1], Math.sin(a) * n[0]], m, [s / seg, y], T); }
        this.grid(1, seg, start, false);
      }
      return this;
    }
    can(r, h, b, m, T, seg = 36) { const p = [[0, -h / 2]], c = 4; b = Math.min(b, r, h / 2); for (let i = 0; i <= c; i++) p.push([r - b + b * Math.sin(i / c * Math.PI / 2), -h / 2 + b - b * Math.cos(i / c * Math.PI / 2)]); for (let i = 0; i <= c; i++) p.push([r - b + b * Math.cos(i / c * Math.PI / 2), h / 2 - b + b * Math.sin(i / c * Math.PI / 2)]); p.push([0, h / 2]); return this.lathe(p, m, T, seg); }
    ball(r, m, T, seg = 24) { const p = [], n = seg >> 1; for (let i = 0; i <= n; i++) p.push([Math.sin(i / n * Math.PI) * r, -Math.cos(i / n * Math.PI) * r]); return this.lathe(p, m, T, seg); }
    tube(pts, r, m, T, seg = 10) {
      let up = Math.abs(V.norm(V.sub(pts[1], pts[0]))[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0]; const start = this.n;
      pts.forEach((p, i) => { const d = V.norm(V.sub(pts[Math.min(i + 1, pts.length - 1)], pts[Math.max(i - 1, 0)])), x = V.norm(V.cross(up, d)); up = V.cross(d, x); const R = typeof r === "function" ? r(i / (pts.length - 1)) : r; for (let s = 0; s <= seg; s++) { const a = s / seg * Math.PI * 2, n = V.add(V.mul(x, Math.cos(a)), V.mul(up, Math.sin(a))); this.put(V.add(p, V.mul(n, R)), n, m, [i / (pts.length - 1), s / seg], T); } });
      this.grid(pts.length - 1, seg, start, true); return this;
    }
    quad(w, h, m, T) { const s = this.n; for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) this.put([x * w / 2, y * h / 2, 0], [0, 0, 1], m, [(x + 1) / 2, (y + 1) / 2], T); this.i.push(s, s + 1, s + 2, s, s + 2, s + 3); return this; }
    // A surface from a distance function (surface nets): smooth bodies and hands.
    skin(f, lo, hi, cell, m, T, leap) {
      const N = lo.map((l, i) => Math.ceil((hi[i] - l) / cell) + 1), [X, Y, Z] = N, g = new Float32Array(X * Y * Z), id = new Int32Array(X * Y * Z).fill(-1), k = (x, y, z) => x + X * (y + Y * z);
      for (let z = 0; z < Z; z++) for (let y = 0; y < Y; y++) for (let x = 0; x < X; x++) { const d = g[k(x, y, z)] = f(lo[0] + x * cell, lo[1] + y * cell, lo[2] + z * cell); if (leap) for (let far = Math.floor(Math.abs(d) * 0.55 / cell); far > 0 && x < X - 1; far--) g[k(++x, y, z)] = d; }
      const start = this.n; let count = 0;
      for (let z = 0; z < Z - 1; z++) for (let y = 0; y < Y - 1; y++) for (let x = 0; x < X - 1; x++) {
        let s = [0, 0, 0], n = 0; const c = (i) => g[k(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2))];
        for (let a = 0; a < 8; a++) for (const bit of [1, 2, 4]) if (!(a & bit)) { const A = c(a), B = c(a | bit); if ((A < 0) !== (B < 0)) { const t = A / (A - B); s[0] += (a & 1) + (bit === 1 ? t : 0); s[1] += (a >> 1 & 1) + (bit === 2 ? t : 0); s[2] += (a >> 2) + (bit === 4 ? t : 0); n++; } }
        if (!n) continue;
        const p = [lo[0] + (x + s[0] / n) * cell, lo[1] + (y + s[1] / n) * cell, lo[2] + (z + s[2] / n) * cell], e = cell * 0.6;
        id[k(x, y, z)] = start + count++;
        this.put(p, V.norm([f(p[0] + e, p[1], p[2]) - f(p[0] - e, p[1], p[2]), f(p[0], p[1] + e, p[2]) - f(p[0], p[1] - e, p[2]), f(p[0], p[1], p[2] + e) - f(p[0], p[1], p[2] - e)]), m, [p[0], p[1]], T);
      }
      const face = (a, b, c, d, flip) => { if (a < 0 || b < 0 || c < 0 || d < 0) return; flip ? this.i.push(a, c, b, a, d, c) : this.i.push(a, b, c, a, c, d); };
      for (let z = 1; z < Z - 1; z++) for (let y = 1; y < Y - 1; y++) for (let x = 1; x < X - 1; x++) {
        const o = g[k(x, y, z)] < 0;
        if (o !== (g[k(x + 1, y, z)] < 0)) face(id[k(x, y - 1, z - 1)], id[k(x, y, z - 1)], id[k(x, y, z)], id[k(x, y - 1, z)], !o);
        if (o !== (g[k(x, y + 1, z)] < 0)) face(id[k(x - 1, y, z - 1)], id[k(x - 1, y, z)], id[k(x, y, z)], id[k(x, y, z - 1)], !o);
        if (o !== (g[k(x, y, z + 1)] < 0)) face(id[k(x - 1, y - 1, z)], id[k(x, y - 1, z)], id[k(x, y, z)], id[k(x - 1, y, z)], !o);
      }
      return this;
    }
  }
  const curve = (pts, n = 40) => { const o = [], L = pts.length - 1; for (let i = 0; i <= n; i++) { const u = i / n * L, k = Math.min(Math.floor(u), L - 1), t = u - k, p = (j) => pts[clamp(j, 0, L)]; o.push([0, 1, 2].map((a) => { const [A, B, C, D] = [p(k - 1)[a], p(k)[a], p(k + 1)[a], p(k + 2)[a]]; return 0.5 * (2 * B + (C - A) * t + (2 * A - 5 * B + 4 * C - D) * t * t + (3 * B - A - 3 * C + D) * t * t * t); })); } return o; };

  // ---------- Shaders.
  const VS = `#version 300 es
layout(location=0) in vec3 P;layout(location=1) in vec3 N;layout(location=2) in vec3 C;layout(location=3) in vec3 K;layout(location=4) in vec2 U;layout(location=5) in vec4 I;layout(location=6) in vec4 J;
uniform mat4 VP,M,SM;out vec3 w,n,c,k;out vec2 u;out vec4 s;
void main(){vec4 q=M*vec4(P*I.w+I.xyz,1.);w=q.xyz;n=mat3(M)*N;c=C*J.rgb;k=vec3(K.xy,K.z*J.a);u=U;s=SM*q;gl_Position=VP*q;}`;
  const FS = `#version 300 es
precision highp float;precision highp sampler2DShadow;in vec3 w,n,c,k;in vec2 u;in vec4 s;out vec4 o;
uniform vec3 eye,sunD,sunC,skyT,skyB,box,fogC,tint;uniform float fog,alpha,glow,time,bump,useMap,shade;uniform sampler2D map;uniform sampler2DShadow sh;uniform highp sampler3D NZ;uniform vec4 LP[4];uniform vec3 LC[4];
// Turned off the axes, so the grain never lines up with a wall.
const mat3 TW=mat3(.36,.48,-.8,-.8,.6,0.,.48,.64,.6);
vec4 nz(vec3 x){vec3 i=floor(x),f=x-i;f=f*f*(3.-2.*f);return texture(NZ,(i+f+.5)/64.);}float no(vec3 x){return nz(x).r;}
vec3 env(vec3 d,float r){float b=.04+r*.7;vec3 e=mix(skyB,skyT,smoothstep(-.5-r*.4,.6+r*.4,d.y));
 vec2 a=d.xz/max(d.y,.05);float q=smoothstep(b,-b,abs(a.x-.25)-.75)*smoothstep(b,-b,abs(a.y+.1)-.28)*step(.0,d.y);float z=smoothstep(b,-b,abs(d.x+.82)-.1)*smoothstep(b,-b,abs(d.y-.25)-.4);return e+box*(q+z*.55)*(1.-r*.6);}
float ggx(float nh,float a){float d=nh*nh*(a*a-1.)+1.;return a*a/(3.1416*d*d);}
vec3 lit(vec3 N,vec3 E,vec3 L,vec3 col,vec3 F0,float r,float m){float nl=max(dot(N,L),0.);vec3 H=normalize(E+L);float a=max(r*r,.02),nv=max(dot(N,E),.05),g=(r+1.)*(r+1.)/8.;vec3 F=F0+(1.-F0)*pow(1.-max(dot(H,E),0.),5.);
 float G=1./((nl*(1.-g)+g)*(nv*(1.-g)+g)*4.);return (col*(1.-m)/3.1416*(1.-F)+F*ggx(max(dot(N,H),0.),a)*G)*nl;}
void main(){vec3 N=normalize(n),E=normalize(eye-w);if(!gl_FrontFacing)N=-N;vec3 col=c*tint;float r=k.x,m=k.y;vec3 em=vec3(0);
 if(bump==1.){vec3 q=w*60.;float a=no(q),e=.35;N=normalize(N+(vec3(no(q+vec3(e,0,0)),no(q+vec3(0,e,0)),no(q+vec3(0,0,e)))-a)*1.1);float f=no(w*7.);col*=.86+.24*f+.12*a;r=clamp(r+.2*a-.1,.1,1.);}
 if(bump==2.){float g=no(vec3(w.x*2.2,w.y*26.,w.z*26.)),h=no(vec3(w.x*7.,w.y*90.,w.z*90.));col*=.72+.36*g+.14*h;r+=.12*h;}
 if(bump==3.){float d=length(eye-w),q=smoothstep(4.,1.,d);vec4 g=mix(nz(TW*w*290.),nz(TW*TW*w*170.),.45);col*=.93+.1*no(w*3.)+(g.r-.5)*.17*q;N=normalize(N+(g.gba-.5)*.22*q);}
 vec4 t=vec4(1);if(useMap>0.){t=texture(map,u);if(useMap==1.){col=vec3(.004);em=pow(t.rgb,vec3(2.2))*glow;r=.16;if(bump==4.)em*=.12+1.1*pow(max(dot(N,E),0.),1.6);}else col*=pow(t.rgb,vec3(2.2));}
 vec3 F0=mix(vec3(.04),col,m);float vis=1.;vec3 q=s.xyz/s.w*.5+.5;
 if(shade>0.&&all(greaterThan(q,vec3(0)))&&all(lessThan(q,vec3(1)))){vis=0.;float a=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))))*6.28;for(int i=0;i<12;i++){float f=sqrt((float(i)+.5)/12.)*.0034;a+=2.4;vis+=texture(sh,vec3(q.xy+vec2(cos(a),sin(a))*f,q.z-.0011));}vis/=12.;}
 vec3 L=lit(N,E,sunD,col,F0,r,m)*sunC*vis;
 for(int i=0;i<4;i++){vec3 d=LP[i].xyz-w;float l=length(d);if(LP[i].w>0.)L+=lit(N,E,d/l,col,F0,r,m)*LC[i]/(1.+l*l*LP[i].w);}
 float nv=max(dot(N,E),0.);vec4 a4=r*vec4(-1.,-.0275,-.572,.022)+vec4(1.,.0425,1.04,-.04);float a0=min(a4.x*a4.x,exp2(-9.28*nv))*a4.x+a4.y;vec2 ab=vec2(-1.04,1.04)*a0+a4.zw;
 L+=env(N,1.)*col*(1.-m)*.9+env(reflect(-E,N),r)*(F0*ab.x+ab.y)*mix(.55,1.,vis);
 L+=em+col*k.z*(useMap==1.?0.:1.)*glow;float f=1.-exp(-pow(length(eye-w)*fog,2.));o=vec4(mix(L,fogC,f),alpha*(useMap==2.?t.a:1.));}`;
  const SV = `#version 300 es
layout(location=0) in vec3 P;layout(location=5) in vec4 I;uniform mat4 VP,M;void main(){gl_Position=VP*M*vec4(P*I.w+I.xyz,1.);}`;
  const SF = `#version 300 es
precision mediump float;void main(){}`;
  const PV = `#version 300 es
out vec2 u;void main(){u=vec2(gl_VertexID&1,gl_VertexID>>1)*2.;gl_Position=vec4(u*2.-1.,0,1);}`;
  const AO = `#version 300 es
precision highp float;in vec2 u;out vec4 o;uniform sampler2D D;uniform vec4 Q;uniform vec2 S,k,F;uniform float R;
vec3 pos(vec2 p){float z=texture(D,min(p*k,k-.5/F)).r*2.-1.,d=Q.w/(z+Q.z);return vec3((p*2.-1.)*d/Q.xy,-d);}
void main(){vec3 p=pos(u);vec3 N=normalize(cross(dFdx(p),dFdy(p)));float a=fract(52.98*fract(dot(gl_FragCoord.xy,vec2(.0671,.00584))))*6.28,s=0.,rad=R*Q.y/-p.z*.5;for(int i=0;i<14;i++){a+=2.4;float f=sqrt((float(i)+.5)/14.);vec3 q=pos(u+vec2(cos(a),sin(a))*f*min(rad,.14)*vec2(S.y/S.x,1.))-p;float l=length(q);s+=max(dot(N,q)/max(l,1e-4)-.12,0.)*smoothstep(R*1.6,R*.2,l);}o=vec4(vec3(clamp(1.-s/14.*2.1,0.,1.)),1.);}`;
  const BL = `#version 300 es
precision highp float;in vec2 u;out vec4 o;uniform sampler2D D;uniform vec2 S,k,F;uniform float cut,n;void main(){vec3 s=vec3(0);
 // First only the bright parts, at a quarter of the size. The other passes blur that.
 if(cut>0.){for(int y=0;y<2;y++)for(int x=0;x<2;x++){vec3 c=min(texture(D,min(u*k+(vec2(x,y)*2.-1.)/F,k-.5/F)).rgb,vec3(14.));s+=c*smoothstep(cut,cut*2.2,max(c.r,max(c.g,c.b)));}o=vec4(s/4.,1.);return;}
 float t=0.;for(int i=-6;i<=6;i++){float g=exp(-float(i*i)/14.);vec3 c=min(texture(D,min((u+S*float(i))*k,k-.5*n/F)).rgb,vec3(14.));s+=c*g;t+=g;}o=vec4(s/t,1.);}`;
  // Out-of-focus blur: near things spill over what is behind them, never the other way round.
  const DF = `#version 300 es
precision highp float;in vec2 u;out vec4 o;uniform sampler2D D,Z;uniform vec2 S,Q,k,F;uniform float focus,lens;
vec2 at(vec2 p){return min(p*k,k-.5/F);}float far(vec2 p){return Q.y/(texture(Z,at(p)).r*2.-1.+Q.x);}float soft(float d){return min(abs(d-focus)/d*lens,.016)*S.y;}
// A sharp thing leaves its place to whatever lies behind it, so its colour never leaks into the blur around it. Alpha: how much a nearer blurred thing covers this place.
void main(){float d=far(u),m=soft(d),R=.016*S.y,a=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))))*6.2832,own=smoothstep(.05,.24,m/R),t=.01+own,n=0.;vec3 c=min(texture(D,at(u)).rgb,vec3(9.))*t;
 for(int i=0;i<TAPS;i++){a+=2.39996;float r=sqrt((float(i)+.5)/float(TAPS))*R;vec2 q=u+vec2(cos(a),sin(a))*r/S;float e=far(q),b=soft(e),w;if(e>d)w=mix(.2*smoothstep(.05,.24,b/R),smoothstep(r-1.,r+1.,min(b,m*2.)),own);else{w=smoothstep(r-1.,r+1.,b);if(e<d*.98)n+=w;}c+=min(texture(D,at(q)).rgb,vec3(9.))*w;t+=w;}o=vec4(c/t,smoothstep(0.,.3,n/float(TAPS)));}`;
  // Smooths the grain of the two passes above, four by four pixels at a time.
  const SM = `#version 300 es
precision highp float;in vec2 u;out vec4 o;uniform sampler2D D;uniform vec2 k,F;void main(){vec4 s=vec4(0);for(int y=0;y<2;y++)for(int x=0;x<2;x++)s+=texture(D,min(u*k+(vec2(x,y)*2.-1.5)*2./F,k-1./F));o=s/4.;}`;
  const FX = `#version 300 es
precision highp float;in vec2 u;out vec4 o;uniform sampler2D D,A,B,B2,Z,DF;uniform float ao,bloom,expo,alpha,time,vig,focus,lens,edge;uniform vec2 k,F,Q;
vec2 at(float n){return min(u*k,k-.5*n/F);}
// Smooth edges: looks for the direction of an edge and blends along it. Bright values are squeezed first, so a lit edge smooths like any other.
vec3 pick(vec2 o){vec3 c=texture(D,min(u*k+o/F,k-.5/F)).rgb;return c/(1.+max(c.r,max(c.g,c.b)));}float lum(vec3 c){return dot(c,vec3(.3,.59,.11));}
float own(vec2 o){float d=Q.y/(texture(Z,min(u*k+o/F,k-.5/F)).r*2.-1.+Q.x);return smoothstep(.05,.24,min(abs(d-focus)/d*lens,.016)/.016);}
vec3 clean(){vec3 M=pick(vec2(0));float m=lum(M),a=lum(pick(vec2(-1,-1))),b=lum(pick(vec2(1,-1))),c=lum(pick(vec2(-1,1))),d=lum(pick(vec2(1,1))),lo=min(m,min(min(a,b),min(c,d))),hi=max(m,max(max(a,b),max(c,d)));vec3 o=M;
 if(hi-lo>max(.012,hi*.08)){vec2 v=vec2(c+d-a-b,a+c-b-d);v=clamp(v/(min(abs(v.x),abs(v.y))+max((a+b+c+d)*.03,.004)),-6.,6.);vec3 A=.5*(pick(v*-.1667)+pick(v*.1667)),B=A*.5+.25*(pick(v*-.5)+pick(v*.5));float l=lum(B);o=l<lo||l>hi?A:B;}
 return o/max(1.-max(o.r,max(o.g,o.b)),.004);}
vec3 crisp(vec3 c){vec3 C=c/(1.+max(c.r,max(c.g,c.b))),a=pick(vec2(0,-1)),b=pick(vec2(0,1)),e=pick(vec2(1,0)),w=pick(vec2(-1,0)),lo=min(C,min(min(a,b),min(e,w))),hi=max(C,max(max(a,b),max(e,w)));C=clamp(C+(C*4.-a-b-e-w)*.34,mix(lo,C,-.12),mix(hi,C,-.12));C=max(C,0.);return C/max(1.-max(C.r,max(C.g,C.b)),.004);}
void main(){vec3 c=crisp(edge>0.?clean():texture(D,at(1.)).rgb);
 // Camera focus: only what is at the right distance is sharp.
 if(lens>0.){vec4 b=texture(DF,at(2.));float m=(own(vec2(0))*2.+own(vec2(-1,-1))+own(vec2(1,-1))+own(vec2(-1,1))+own(vec2(1,1)))/6.;c=mix(c,b.rgb,max(m,b.a));}
 if(ao>0.)c*=mix(1.,texture(A,at(2.)).r,ao);
 c+=(texture(B,at(4.)).rgb*.6+texture(B2,at(14.)).rgb*.8)*bloom;vec2 q=u-.5;c*=1.-vig*dot(q,q)*1.3;c*=expo;c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14);c=pow(clamp(c,0.,1.),vec3(1./2.2));c+=(fract(sin(dot(gl_FragCoord.xy+time,vec2(12.9,78.2)))*43758.5)-.5)*.014;o=vec4(c*alpha,alpha);}`;

  function make(canvas, { ao = true, shadow = 2048 } = {}) {
    const gl = canvas.getContext("webgl2", { antialias: false, alpha: false, powerPreference: "high-performance" }); if (!gl) return null;
    const hdr = !!gl.getExtension("EXT_color_buffer_float") || !!gl.getExtension("EXT_color_buffer_half_float"), phone = matchMedia("(pointer: coarse)").matches;
    const program = (v, f) => { const p = gl.createProgram(); for (const [t, s] of [[gl.VERTEX_SHADER, v], [gl.FRAGMENT_SHADER, f]]) { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(x)); gl.attachShader(p, x); } gl.linkProgram(p); const names = {}; for (let i = 0; i < gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i++) { const n = gl.getActiveUniform(p, i).name.replace("[0]", ""); names[n] = gl.getUniformLocation(p, n); } return { p, u: names }; };
    const main = program(VS, FS), cast = program(SV, SF), aoP = program(PV, AO), blur = program(PV, BL), fx = program(PV, FX), lensP = program(PV, DF.replace(/TAPS/g, phone ? "12" : "16")), calm = program(PV, SM), none = gl.createVertexArray();
    const texture = (w, h, inner, format, type, filter = gl.LINEAR) => { const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t); gl.texImage2D(gl.TEXTURE_2D, 0, inner, w, h, 0, format, type, null); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, filter], [gl.TEXTURE_MAG_FILTER, filter], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v); return t; };
    const frame = (...parts) => { const f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); for (const [where, t, rb] of parts) rb ? gl.framebufferRenderbuffer(gl.FRAMEBUFFER, where, gl.RENDERBUFFER, t) : gl.framebufferTexture2D(gl.FRAMEBUFFER, where, gl.TEXTURE_2D, t, 0); return f; };
    const sT = texture(shadow, shadow, gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE); const sF = frame([gl.DEPTH_ATTACHMENT, sT]);
    const blank = texture(1, 1, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), grain = gl.createTexture(); gl.bindTexture(gl.TEXTURE_3D, grain); { const n = 64 ** 3 * 4, d = new Uint8Array(n); let q = 77; for (let i = 0; i < n; i++) { q = Math.imul(q ^ q >>> 15, 0x2c1b3c6d) + 0x9e3779b9 | 0; d[i] = q >>> 11; } gl.texImage3D(gl.TEXTURE_3D, 0, gl.RGBA8, 64, 64, 64, 0, gl.RGBA, gl.UNSIGNED_BYTE, d); for (const f of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_3D, f, gl.LINEAR); }
    // W, H: room for the sharpest picture (a multiple of 28, so every smaller copy fits exactly). cw, ch: the page's own pixels.
    let T = null, W = 0, H = 0, cw = 0, ch = 0;
    function size() {
      const d = Math.min(devicePixelRatio || 1, 2, Math.sqrt(5.4e6 / Math.max(1, canvas.clientWidth * canvas.clientHeight))); let w = Math.max(2, Math.round(canvas.clientWidth * d)), h = Math.max(2, Math.round(canvas.clientHeight * d)); if (w === cw && h === ch) return; cw = canvas.width = w; ch = canvas.height = h; w = Math.ceil(w / 28) * 28; h = Math.ceil(h / 28) * 28; if (w === W && h === H) return;
      W = w; H = h; if (T) { T.t.forEach((t) => gl.deleteTexture(t)); T.r.forEach((r) => gl.deleteRenderbuffer(r)); T.f.forEach((f) => gl.deleteFramebuffer(f)); }
      const cf = hdr ? [gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT] : [gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE], samples = d < 1.45 ? Math.min(4, gl.getParameter(gl.MAX_SAMPLES)) : 0, rb = (f) => { const r = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, r); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, f, w, h); return r; };
      const rc = samples && rb(cf[0]), rd = samples && rb(gl.DEPTH_COMPONENT24), col = texture(w, h, ...cf), dep = texture(w, h, gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, gl.NEAREST), at2 = texture(w / 2, h / 2, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), at3 = texture(w / 2, h / 2, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), b = [4, 4, 4, 14, 14].map((s) => { const t = texture(w / s, h / s, ...cf); return { t, s, f: frame([gl.COLOR_ATTACHMENT0, t]) }; });
      const rs = frame([gl.COLOR_ATTACHMENT0, col], [gl.DEPTH_ATTACHMENT, dep]);
      T = { rs, ms: samples ? frame([gl.COLOR_ATTACHMENT0, rc, 1], [gl.DEPTH_ATTACHMENT, rd, 1]) : rs, ao: frame([gl.COLOR_ATTACHMENT0, at2]), ao2: frame([gl.COLOR_ATTACHMENT0, at3]), col, dep, at2, at3, b, cf }; T.t = [col, dep, at2, at3, ...b.map((x) => x.t)]; T.r = samples ? [rc, rd] : []; T.f = [...new Set([T.ms, T.rs]), T.ao, T.ao2, ...b.map((x) => x.f)];
    }
    // A shape on the graphics card. `many` makes room for copies: place 3, size 1, tint 3, glow 1 each.
    function mesh(s, many = 0) {
      const a = gl.createVertexArray(); gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(s.v), gl.STATIC_DRAW);
      [3, 3, 3, 3, 2].reduce((o, n, i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, 56, o); return o + n * 4; }, 0);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint32Array(s.i), gl.STATIC_DRAW); let ib = null;
      if (many) { ib = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, ib); gl.bufferData(gl.ARRAY_BUFFER, many * 32, gl.DYNAMIC_DRAW); for (const [l, o] of [[5, 0], [6, 16]]) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, 4, gl.FLOAT, false, 32, o); gl.vertexAttribDivisor(l, 1); } }
      gl.bindVertexArray(null);
      return { a, n: s.i.length, many, count: many, fill(data) { gl.bindBuffer(gl.ARRAY_BUFFER, ib); gl.bufferSubData(gl.ARRAY_BUFFER, 0, data); this.count = data.length / 8; } };
    }
    function picture(source, mip) { const t = texture(1, 1, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE); const one = { t, update() { gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, source); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false); if (mip) { gl.generateMipmap(gl.TEXTURE_2D); const slant = gl.getExtension("EXT_texture_filter_anisotropic"); if (slant) gl.texParameterf(gl.TEXTURE_2D, slant.TEXTURE_MAX_ANISOTROPY_EXT, 8); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); } } }; one.update(); return one; }
    const still = at(), zero4 = [0, 0, 0, 1];
    const drawMesh = (m) => { gl.bindVertexArray(m.a); if (m.many) gl.drawElementsInstanced(gl.TRIANGLES, m.n, gl.UNSIGNED_INT, 0, m.count); else { gl.vertexAttrib4f(5, ...zero4); gl.vertexAttrib4f(6, 1, 1, 1, 1); gl.drawElements(gl.TRIANGLES, m.n, gl.UNSIGNED_INT, 0); } };
    const bind = (unit, t, loc) => { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t); gl.uniform1i(loc, unit); };
    /* Draws one scene. items: { mesh, m, tint, alpha, glow, bump, map, mapKind, cast, hide }. detail: share of full sharpness. */
    function draw(items, cam, light, { alpha = 1, first = true, time = 0, detail = 1 } = {}) {
      size(); const share = clamp(scale * detail, 0.3, 1), w = Math.max(28, Math.round(W * share / 28) * 28), h = Math.max(28, Math.round(H * share / 28) * 28), kx = w / W, ky = h / H, aspect = cw / ch, near = cam.near || 0.05, far = cam.far || 60, P = lens(cam.fov, aspect, near, far, cam.sx || 0, cam.sy || 0), view = look(cam.eye, cam.to, cam.up), VP = mul(P, view);
      const D = V.norm(light.dir), c = light.at || [0, 0, 0], e = light.span || 4, SM = mul(flat(e, e, 0.1, e * 6), look(V.add(c, V.mul(D, e * 3)), c, Math.abs(D[1]) > 0.98 ? [0, 0, 1] : [0, 1, 0]));
      const shown = items.filter((i) => !i.hide); gl.enable(gl.DEPTH_TEST); gl.disable(gl.BLEND);
      gl.bindFramebuffer(gl.FRAMEBUFFER, sF); gl.viewport(0, 0, shadow, shadow); gl.clear(gl.DEPTH_BUFFER_BIT); gl.useProgram(cast.p); gl.uniformMatrix4fv(cast.u.VP, false, SM); gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(2, 4);
      for (const i of shown) if (i.cast !== false && (i.alpha ?? 1) > 0.5) { gl.uniformMatrix4fv(cast.u.M, false, i.m || still); drawMesh(i.mesh); } gl.disable(gl.POLYGON_OFFSET_FILL);
      gl.bindFramebuffer(gl.FRAMEBUFFER, T.ms); gl.viewport(0, 0, w, h); gl.clearColor(...light.fogC, 1); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT); gl.useProgram(main.p); const u = main.u;
      gl.uniformMatrix4fv(u.VP, false, VP); gl.uniformMatrix4fv(u.SM, false, SM); gl.uniform3fv(u.eye, cam.eye); gl.uniform3fv(u.sunD, D); gl.uniform3fv(u.sunC, light.sun); gl.uniform3fv(u.skyT, light.sky); gl.uniform3fv(u.skyB, light.ground); gl.uniform3fv(u.box, light.box); gl.uniform3fv(u.fogC, light.fogC); gl.uniform1f(u.fog, light.fog || 0); gl.uniform1f(u.shade, 1); gl.uniform1f(u.time, time);
      const lp = new Float32Array(16), lc = new Float32Array(12); (light.lamps || []).slice(0, 4).forEach((l, i) => { lp.set([...l.at, l.fall || 2], i * 4); lc.set(l.color, i * 3); }); gl.uniform4fv(u.LP, lp); gl.uniform3fv(u.LC, lc); bind(1, sT, u.sh); gl.activeTexture(gl.TEXTURE6); gl.bindTexture(gl.TEXTURE_3D, grain); gl.uniform1i(u.NZ, 6);
      const one = (i) => { gl.uniformMatrix4fv(u.M, false, i.m || still); gl.uniform3fv(u.tint, i.tint || [1, 1, 1]); gl.uniform1f(u.alpha, i.alpha ?? 1); gl.uniform1f(u.glow, i.glow ?? 1); gl.uniform1f(u.bump, i.bump || 0); gl.uniform1f(u.useMap, i.map ? i.mapKind || 1 : 0); bind(0, i.map ? i.map.t : blank, u.map); drawMesh(i.mesh); };
      const clear = (i) => (i.alpha ?? 1) < 1 || i.mapKind === 2; shown.filter((i) => !clear(i)).forEach(one);
      gl.enable(gl.BLEND); gl.depthMask(false); for (const i of shown.filter(clear)) { gl.blendFunc(gl.SRC_ALPHA, i.add ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(!!i.solid); one(i); } gl.depthMask(true); gl.disable(gl.BLEND);
      if (T.ms !== T.rs) { gl.bindFramebuffer(gl.READ_FRAMEBUFFER, T.ms); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, T.rs); gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT, gl.NEAREST); gl.invalidateFramebuffer(gl.READ_FRAMEBUFFER, [gl.COLOR_ATTACHMENT0, gl.DEPTH_ATTACHMENT]); }
      gl.disable(gl.DEPTH_TEST); gl.bindVertexArray(none); const pass = (f, s, p) => { gl.bindFramebuffer(gl.FRAMEBUFFER, f); s ? gl.viewport(0, 0, w / s, h / s) : gl.viewport(0, 0, cw, ch); gl.useProgram(p.p); gl.uniform2f(p.u.k, kx, ky); gl.uniform2f(p.u.F, W, H); return p.u; }, tri = () => gl.drawArrays(gl.TRIANGLES, 0, 3), useAO = ao && !phone && (light.ao ?? 1) > 0;
      if (useAO) {
        let a = pass(T.ao, 2, aoP); bind(0, T.dep, a.D); gl.uniform4f(a.Q, P[0], P[5], (far + near) / (near - far), 2 * far * near / (near - far)); gl.uniform2f(a.S, w, h); gl.uniform1f(a.R, light.aoR || 0.22); tri();
        a = pass(T.ao2, 2, calm); bind(0, T.at2, a.D); tri(); }
      let from = T.col, size0 = 1; T.b.forEach((b, i) => { const l = pass(b.f, b.s, blur); bind(0, from, l.D); gl.uniform2f(l.S, i % 2 ? 1.2 * b.s / w : 0, i % 2 ? 0 : 1.2 * b.s / h); gl.uniform1f(l.n, size0); gl.uniform1f(l.cut, i ? 0 : light.cut || 1.1); tri(); from = b.t; size0 = b.s; });
      const zq = [(far + near) / (near - far), 2 * far * near / (near - far)]; if (cam.lens) {
        if (!T.df) T.df = [0, 1].map(() => { const t = texture(W / 2, H / 2, ...T.cf), f = frame([gl.COLOR_ATTACHMENT0, t]); T.t.push(t); T.f.push(f); return { t, f }; });
        let l = pass(T.df[0].f, 2, lensP); bind(0, T.col, l.D); bind(1, T.dep, l.Z); gl.uniform2f(l.S, w / 2, h / 2); gl.uniform2f(l.Q, ...zq); gl.uniform1f(l.focus, cam.focus || 1); gl.uniform1f(l.lens, cam.lens); tri();
        l = pass(T.df[1].f, 2, calm); bind(0, T.df[0].t, l.D); tri(); }
      const x = pass(null, 0, fx); if (!first) { gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); } bind(0, T.col, x.D); bind(1, T.at3, x.A); bind(2, T.b[2].t, x.B); bind(3, T.b[4].t, x.B2); bind(4, T.dep, x.Z); bind(5, cam.lens ? T.df[1].t : blank, x.DF);
      gl.uniform1f(x.ao, useAO ? light.ao ?? 1 : 0); gl.uniform1f(x.bloom, light.bloom ?? 0.5); gl.uniform1f(x.expo, light.expo ?? 1); gl.uniform1f(x.alpha, first ? 1 : alpha); gl.uniform1f(x.time, time % 10); gl.uniform1f(x.vig, light.vig ?? 0.7); gl.uniform1f(x.focus, cam.focus || 1); gl.uniform1f(x.lens, cam.lens || 0); gl.uniform1f(x.edge, T.ms === T.rs ? 1 : 0); gl.uniform2f(x.Q, ...zq); tri(); gl.disable(gl.BLEND); gl.activeTexture(gl.TEXTURE0);
      // Where a place in the scene is on the screen, in CSS pixels.
      return { VP, spot(p) { const X = VP[0] * p[0] + VP[4] * p[1] + VP[8] * p[2] + VP[12], Y = VP[1] * p[0] + VP[5] * p[1] + VP[9] * p[2] + VP[13], w = VP[3] * p[0] + VP[7] * p[1] + VP[11] * p[2] + VP[15]; return { x: (X / w * 0.5 + 0.5) * canvas.clientWidth, y: (0.5 - Y / w * 0.5) * canvas.clientHeight, front: w > 0 }; } };
    }
    // Slow computers get fewer pixels, not fewer frames; when there is time to spare, the pixels come back.
    let scale = phone ? 0.85 : 0.8, mean = 16.7, easy = 0, lastTime = 0, roof = 1, wait = 1200, cuts = 0, before = 0, held = false;
    function pace(now) {
      const d = now - lastTime; lastTime = now; if (d > 80 || d <= 0 || held) return; // One long pause is loading, not a slow graphics card.
      mean += (d - mean) * 0.08; easy = mean < 17.6 ? easy + d : 0; if (wait > 0) { wait -= d; return; }
      if (mean > 18.6 && scale > 0.42) {
        // Fewer pixels do not help? Then the browser itself is holding back, to save battery for example, so leave it.
        if (!cuts++) before = mean; else if (cuts > 3 && mean > before * 0.93) { scale = 0.8; held = true; return; }
        roof = scale * 0.97; scale *= mean > 24 ? 0.85 : 0.93; wait = 500; easy = 0;
      } else if (easy > 900 && scale < roof) { scale = Math.min(roof, scale * 1.045); wait = 300; easy = 500; } else if (easy > 8000) { roof = Math.min(1, roof * 1.05); easy = cuts = 0; }
    }
    // The line from the eye through a point on the screen.
    function ray(cam, px, py) { const w = canvas.clientWidth, h = canvas.clientHeight, z = V.norm(V.sub(cam.to, cam.eye)), x = V.norm(V.cross(z, [0, 1, 0])), y = V.cross(x, z), t = Math.tan(cam.fov / 2); return V.norm(V.add(z, V.add(V.mul(x, ((px / w * 2 - 1) - (cam.sx || 0)) * t * w / h), V.mul(y, ((1 - py / h * 2) - (cam.sy || 0)) * t)))); }
    return { gl, mesh, picture, draw, pace, ray, phone, get scale() { return scale; }, fix(v) { scale = v; } };
  }
  const hit = (o, d, lo, hi) => { let a = 0, b = 1e9; for (let i = 0; i < 3; i++) { const p = (lo[i] - o[i]) / d[i], q = (hi[i] - o[i]) / d[i]; a = Math.max(a, Math.min(p, q)); b = Math.min(b, Math.max(p, q)); } return a <= b ? a : null; };
  return { V, at, mul, point, mat, lin, Shape, curve, make, hit, clamp, mix, smooth };
})();
