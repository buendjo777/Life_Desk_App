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
  const bytes = (s) => { if (Uint8Array.fromBase64) return Uint8Array.fromBase64(s); const t = atob(s), b = new Uint8Array(t.length); for (let i = 0; i < b.length; i++) b[i] = t.charCodeAt(i); return b; };
  const known = new Map(), lin = (h) => { let c = known.get(h); if (!c) known.set(h, c = [1, 3, 5].map((i) => { const c = parseInt(h.slice(i, i + 2), 16) / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; })); return [c[0], c[1], c[2]]; };
  // kind: which surface it is made of. The engine draws that surface's grain, weave or pores.
  const KIND = { wood: 2, cloth: 3, planks: 5, plaster: 6, leather: 7, carpet: 8, stone: 9, metal: 10, skin: 11, upwood: 12, paving: 13 };
  const mat = (hex, rough = 0.6, metal = 0, glow = 0, kind = "") => ({ c: lin(hex), k: [rough, metal + 10 * (KIND[kind] || 0), glow] });

  // ---------- Shapes. A vertex is place 3, normal 3, colour 3, kind 3 (rough, metal, glow), picture 2.
  class Shape {
    constructor() { this.v = []; this.i = []; }
    get n() { return this.v.length / 14; }
    put(p, n, m, uv = [0, 0], T) { if (T) { p = point(T, p); n = V.norm(turn(T, n)); } const c = m.c, k = m.k; this.v.push(p[0], p[1], p[2], n[0], n[1], n[2], c[0], c[1], c[2], k[0], k[1], k[2], uv[0], uv[1]); }
    grid(rows, cols, start, close) { for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) { const a = start + r * (cols + 1) + c, b = a + cols + 1; close ? this.i.push(a, a + 1, b, a + 1, b + 1, b) : this.i.push(a, b, a + 1, a + 1, b, b + 1); } }
    box(w, h, d, b, m, T, round = b < 0.0021 ? 1 : 3) {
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
    can(r, h, b, m, T, seg = 36) { const p = [[0, -h / 2]], c = b < 0.0021 ? 1 : 4; b = Math.min(b, r, h / 2); for (let i = 0; i <= c; i++) p.push([r - b + b * Math.sin(i / c * Math.PI / 2), -h / 2 + b - b * Math.cos(i / c * Math.PI / 2)]); for (let i = 0; i <= c; i++) p.push([r - b + b * Math.cos(i / c * Math.PI / 2), h / 2 - b + b * Math.sin(i / c * Math.PI / 2)]); p.push([0, h / 2]); return this.lathe(p, m, T, seg); }
    ball(r, m, T, seg = 24) { const p = [], n = seg >> 1; for (let i = 0; i <= n; i++) p.push([Math.sin(i / n * Math.PI) * r, -Math.cos(i / n * Math.PI) * r]); return this.lathe(p, m, T, seg); }
    tube(pts, r, m, T, seg = 10) {
      let up = Math.abs(V.norm(V.sub(pts[1], pts[0]))[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0]; const start = this.n;
      pts.forEach((p, i) => { const d = V.norm(V.sub(pts[Math.min(i + 1, pts.length - 1)], pts[Math.max(i - 1, 0)])), x = V.norm(V.cross(up, d)); up = V.cross(d, x); const R = typeof r === "function" ? r(i / (pts.length - 1)) : r; for (let s = 0; s <= seg; s++) { const a = s / seg * Math.PI * 2, n = V.add(V.mul(x, Math.cos(a)), V.mul(up, Math.sin(a))); this.put(V.add(p, V.mul(n, R)), n, m, [i / (pts.length - 1), s / seg], T); } });
      this.grid(pts.length - 1, seg, start, true); return this;
    }
    quad(w, h, m, T) { const s = this.n; for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) this.put([x * w / 2, y * h / 2, 0], [0, 0, 1], m, [(x + 1) / 2, (y + 1) / 2], T); this.i.push(s, s + 1, s + 2, s, s + 2, s + 3); return this; }
    // A surface from a distance function (surface nets): smooth bodies and hands.
    skin(f, lo, hi, cell, m, T, leap) {
      const [X, Y, Z] = lo.map((l, i) => Math.ceil((hi[i] - l) / cell) + 1), L = X * Y, g = new Float32Array(L * Z), id = new Int32Array(L * Z).fill(-1), k = (x, y, z) => x + X * (y + Y * z), near = [0, 1, X, X + 1, L, L + 1, L + X, L + X + 1], v = new Float64Array(8), edges = [0, 1, 0, 2, 3, 0, 4, 5, 0, 6, 7, 0, 0, 2, 1, 1, 3, 1, 4, 6, 1, 5, 7, 1, 0, 4, 2, 1, 5, 2, 2, 6, 2, 3, 7, 2];
      for (let z = 0; z < Z; z++) for (let y = 0; y < Y; y++) for (let x = 0, o = k(0, y, z); x < X; x++) { const d = g[o + x] = f(lo[0] + x * cell, lo[1] + y * cell, lo[2] + z * cell); if (leap) for (let far = Math.floor(Math.abs(d) * 0.55 / cell); far > 0 && x < X - 1; far--) g[o + ++x] = d; }
      const start = this.n, s = [0, 0, 0]; let count = 0;
      for (let z = 0; z < Z - 1; z++) for (let y = 0; y < Y - 1; y++) for (let x = 0, o = k(0, y, z); x < X - 1; x++, o++) {
        const inside = g[o] < 0; if (g[o + 1] < 0 === inside && g[o + X] < 0 === inside && g[o + X + 1] < 0 === inside && g[o + L] < 0 === inside && g[o + L + 1] < 0 === inside && g[o + L + X] < 0 === inside && g[o + L + X + 1] < 0 === inside) continue;
        for (let i = 0; i < 8; i++) v[i] = g[o + near[i]]; let n = 0; s[0] = s[1] = s[2] = 0;
        for (let i = 0; i < 36; i += 3) { const a = edges[i], A = v[a], B = v[edges[i + 1]]; if (A < 0 === B < 0) continue; s[0] += a & 1; s[1] += a >> 1 & 1; s[2] += a >> 2; s[edges[i + 2]] += A / (A - B); n++; }
        const p = [lo[0] + (x + s[0] / n) * cell, lo[1] + (y + s[1] / n) * cell, lo[2] + (z + s[2] / n) * cell], e = cell * 0.6;
        id[o] = start + count++;
        const a = f(p[0] + e, p[1] - e, p[2] - e), b = f(p[0] - e, p[1] - e, p[2] + e), q = f(p[0] - e, p[1] + e, p[2] - e), r = f(p[0] + e, p[1] + e, p[2] + e); // Four looks around the point give its direction.
        this.put(p, V.norm([a - b - q + r, q + r - a - b, b + r - a - q]), m, [p[0], p[1]], T);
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

  // Turns a camera around: from the screen back into the scene.
  // The same shape with fewer points: whatever lies in one cell, faces the same way and has the same colour becomes one point.
  const lite = (s, c) => {
    const v = s.v, n = v.length / 14, to = new Uint32Array(n), known = new Map(), o = [], num = [], way = (x) => (x > 0.4 ? 1 : x < -0.4 ? 2 : 0);
    for (let i = 0; i < n; i++) {
      const q = i * 14, key = ((((Math.round(v[q] / c) + 2048) * 4096 + Math.round(v[q + 1] / c) + 2048) * 4096 + Math.round(v[q + 2] / c) + 2048) * 27 + way(v[q + 3]) * 9 + way(v[q + 4]) * 3 + way(v[q + 5])) * 2048 + (Math.min(7, v[q + 6] * 8 | 0) << 8 | Math.min(7, v[q + 7] * 8 | 0) << 5 | Math.min(7, v[q + 8] * 8 | 0) << 2 | (v[q + 11] > 0 ? 2 : 0) | (v[q + 10] % 10 > 0.5 ? 1 : 0));
      let k = known.get(key); if (k === undefined) { known.set(key, k = num.length); num.push(0); for (let a = 0; a < 14; a++) o.push(0); } to[i] = k; num[k]++; for (let a = 0; a < 14; a++) o[k * 14 + a] += v[q + a];
    }
    for (let k = 0; k < num.length; k++) for (let a = 0; a < 14; a++) o[k * 14 + a] /= num[k];
    const i = []; for (let t = 0; t < s.i.length; t += 3) { const a = to[s.i[t]], b = to[s.i[t + 1]], d = to[s.i[t + 2]]; if (a !== b && b !== d && a !== d) i.push(a, b, d); } return { v: o, i };
  };
  const undo = (m) => { const a = [0, 1, 2, 3].map((r) => [m[r], m[r + 4], m[r + 8], m[r + 12], +(r === 0), +(r === 1), +(r === 2), +(r === 3)]); for (let i = 0; i < 4; i++) { let p = i; for (let r = i + 1; r < 4; r++) if (Math.abs(a[r][i]) > Math.abs(a[p][i])) p = r; [a[i], a[p]] = [a[p], a[i]]; const d = a[i][i]; for (let c = 0; c < 8; c++) a[i][c] /= d; for (let r = 0; r < 4; r++) if (r !== i) { const f = a[r][i]; for (let c = 0; c < 8; c++) a[r][c] -= f * a[i][c]; } } const o = new Float32Array(16); for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) o[c * 4 + r] = a[r][c + 4]; return o; };

  // ---------- Shaders.
  const VS = `#version 300 es
layout(location=0) in vec3 P;layout(location=1) in vec3 N;layout(location=2) in vec3 C;layout(location=3) in vec3 K;layout(location=4) in vec2 U;layout(location=5) in vec4 I;layout(location=6) in vec4 J;
uniform mat4 VP,M,SM;out vec3 w,n,c,k,ob,on;out vec2 u;out vec4 s;
void main(){vec4 q=M*vec4(P*I.w+I.xyz,1.);w=q.xyz;n=mat3(M)*N;ob=P*I.w;on=N;c=C*J.rgb;k=vec3(K.xy,K.z*J.a);u=U;s=SM*q;gl_Position=VP*q;}`;
  const FS = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;precision highp sampler2DShadow;precision highp sampler3D;precision highp sampler2DArray;in vec3 w,n,c,k,ob,on;in vec2 u;in vec4 s;out vec4 o;uniform float lod,turn;
uniform mat4 M;uniform vec4 part,deep;uniform vec3 eye,sunD,sunC,skyT,skyB,box,fogC,tint,CA,CB,GB;uniform float fog,alpha,glow,time,bump,useMap,shade,GM,soft,glass,dry;uniform sampler2D map,SR;uniform sampler2DShadow sh;uniform sampler3D NZ,G0,G1;uniform samplerCube CU;uniform sampler2DArray MT;uniform vec4 LP[4],CP,GA;uniform vec3 LC[4];
// Turned off the axes, so the grain never lines up with a wall.
const mat3 TW=mat3(.36,.48,-.8,-.8,.6,0.,.48,.64,.6);
// For each kind of surface: its layer, the size of one tile in metres, how deep the relief is and how much the shine varies.
const float LY[14]=float[14](0.,0.,0.,1.,0.,2.,3.,4.,5.,6.,7.,8.,0.,9.);uniform float SC[14],ST[14],RS[14];uniform sampler2DArray MC;uniform sampler2D NR;
vec4 nz(vec3 x){vec3 i=floor(x),f=x-i;f=f*f*(3.-2.*f);return texture(NZ,(i+f+.5)/64.);}float no(vec3 x){return nz(x).r;}
vec3 env(vec3 d,float r){float b=.04+r*.7;vec3 e=mix(skyB,skyT,smoothstep(-.5-r*.4,.6+r*.4,d.y));
 vec2 a=d.xz/max(d.y,.05);float q=smoothstep(b,-b,abs(a.x-.25)-.75)*smoothstep(b,-b,abs(a.y+.1)-.28)*step(.0,d.y);float z=smoothstep(b,-b,abs(d.x+.82)-.1)*smoothstep(b,-b,abs(d.y-.25)-.4);return e+box*(q+z*.55)*(1.-r*.6);}
// What a shiny surface reflects: a picture of the room around it, shifted to fit where the surface stands.
vec3 refl(vec3 R,float r){if(CP.w<.5)return env(R,r);vec3 d=R;if(CP.w>1.5){vec3 f=max((CA-w)/R,(CB-w)/R);d=w+R*min(f.x,min(f.y,f.z))-CP.xyz;}return textureLod(CU,d,r*(1.9-.9*r)*6.).rgb;}
// Bounced light, worked out beforehand on a grid of points in the room.
vec3 gi(vec3 p,vec3 N){vec3 q=(p-GA.xyz)*GB,a=texture(G0,q).rgb,d=texture(G1,q).xyz*2.-1.;float l=clamp(length(d),.001,.93),e=1.+2.*l,A=(1.-l)/(1.+l);return a*a*GM*(A+(1.-A)*(e+1.)*pow(max(.5+.5*dot(d/l,N),0.),e));}
float ggx(float nh,float a){float d=nh*nh*(a*a-1.)+1.;return a*a/(3.1416*d*d);}
vec3 wrap=vec3(0);
vec3 lit(vec3 N,vec3 E,vec3 L,vec3 col,vec3 F0,float r,float m){float d=dot(N,L),nl=max(d,0.);vec3 H=normalize(E+L);float a=max(r*r,.02),nv=max(dot(N,E),.05),g=(r+1.)*(r+1.)/8.;vec3 F=F0+(1.-F0)*pow(1.-max(dot(H,E),0.),5.);
 float G=1./((nl*(1.-g)+g)*(nv*(1.-g)+g)*4.);return col*(1.-m)/3.1416*(1.-F)*clamp((d+wrap)/(1.+wrap),0.,1.)+F*ggx(max(dot(N,H),0.),a)*G*nl;}
// Hair shines along its length: a white streak, and a wider one in its own colour.
vec3 strand(vec3 T,vec3 N,vec3 E,vec3 L,vec3 col){vec3 H=normalize(E+L);float a=dot(normalize(T+N*.1),H),b=dot(normalize(T-N*.14),H);return (vec3(.05)*pow(max(1.-a*a,0.),70.)+col*.5*pow(max(1.-b*b,0.),11.))*smoothstep(-.25,.6,dot(N,L));}
// A drawn view stands on a round wall and a floor, so it shifts as you walk. R: how far the wall is. G: how far down the floor is.
vec3 meet(vec3 d,float R,float G){vec3 O=vec3(eye.x,eye.y-deep.w,eye.z);float a=max(dot(d.xz,d.xz),1e-4),b=dot(O.xz,d.xz),t=(sqrt(max(b*b-a*(dot(O.xz,O.xz)-R*R),0.))-b)/a;if(d.y<0.&&G>0.)t=min(t,(O.y+G)/-d.y);return normalize(O+d*t);}
vec2 strip(vec3 d){return clamp(vec2((atan(d.z,d.x)-part.x)/part.y,(asin(clamp(d.y,-1.,1.))-part.z)/part.w),.001,.999);}
void main(){if(useMap==4.||useMap==6.){vec3 d=normalize(w-eye);if(useMap==6.)d=normalize(d+vec3(0.,1.-tint.x,0.));vec2 q=vec2(fract((atan(d.z,d.x)+bump)/6.28318+.5),1.-acos(clamp(d.y,-1.,1.))/3.14159);vec3 t;if(part.y>0.){t=texture(map,strip(deep.x>0.?meet(d,deep.x,deep.y):d),-.4).rgb;if(deep.z>0.){vec4 a=texture(NR,strip(meet(d,deep.z,0.)),-.5);t=t*(1.-a.a)+a.rgb;}}else if(tint.y<.5){vec2 R=vec2(textureSize(map,0)),z=q*R-.5,f=fract(z),a=1.-f,b=a*a*a/6.,e=(f*f*(3.*f-6.)+4.)/6.,g=(a*a*(3.*a-6.)+4.)/6.,h=f*f*f/6.,A=b+e,B=g+h;z=floor(z)+.5;vec2 l=(z-1.+e/A)/R,r=(z+1.+h/B)/R;t=(textureLod(map,l,0.).rgb*A.x+textureLod(map,vec2(r.x,l.y),0.).rgb*B.x)*A.y+(textureLod(map,vec2(l.x,r.y),0.).rgb*A.x+textureLod(map,r,0.).rgb*B.x)*B.y;}else t=textureLod(map,q,0.).rgb;if(useMap==6.){t=pow(t,vec3(2.2));t/=1.04-max(t.r,max(t.g,t.b));}o=vec4(t*glow,1.);return;}
 vec3 N=normalize(n),E=normalize(eye-w);if(!gl_FrontFacing)N=-N;vec3 Ng=N,col=c*tint;float r=k.x,ty=floor(k.y*.1+.02),m=k.y-ty*10.;if(ty<.5)ty=bump;vec3 em=vec3(0);
 if(ty==1.){vec3 q=w*60.;float a=no(q),e=.35;N=normalize(N+(vec3(no(q+vec3(e,0,0)),no(q+vec3(0,e,0)),no(q+vec3(0,0,e)))-a)*1.1);float f=no(w*7.);col*=.86+.24*f+.12*a;r=clamp(r+.2*a-.1,.1,1.);wrap=vec3(.4,.15,.08);}
 else if(ty>1.5&&ty!=4.&&ty<13.5){int t=int(ty+.5);bool up=t==12;vec3 p=ob,a=pow(abs(normalize(on)),vec3(6.));a/=a.x+a.y+a.z;if(up){p=p.yxz;a=a.yxz;}p/=SC[t];float l=LY[t];float fine=exp2(lod);vec3 gx=dFdx(p)*fine,gy=dFdy(p)*fine,C=vec3(0);vec4 X=vec4(.5),Y=X,Z=X;a=max(a-.03,0.);a/=a.x+a.y+a.z;
  if(a.x>0.){X=textureGrad(MT,vec3(p.zy,l),gx.zy,gy.zy);C+=textureGrad(MC,vec3(p.zy,l),gx.zy,gy.zy).rgb*a.x;}if(a.y>0.){Y=textureGrad(MT,vec3(p.xz,l),gx.xz,gy.xz);C+=textureGrad(MC,vec3(p.xz,l),gx.xz,gy.xz).rgb*a.y;}if(a.z>0.){Z=textureGrad(MT,vec3(p.xy,l),gx.xy,gy.xy);C+=textureGrad(MC,vec3(p.xy,l),gx.xy,gy.xy).rgb*a.z;}vec4 g=X*a.x+Y*a.y+Z*a.z;vec3 d=vec3(0,X.y-.5,X.x-.5)*a.x+vec3(Y.x-.5,0,Y.y-.5)*a.y+vec3(Z.xy-.5,0)*a.z;if(up)d=d.yxz;
  N=normalize(N+mat3(M)*d*ST[t]);float big=no(TW*w*1.7);col*=C*C*4.*(.9+.2*big);r=clamp(r+(g.b-.5)*RS[t]+(big-.5)*.1,.04,1.);if(t==11)wrap=vec3(.4,.15,.08);}
 vec4 t=vec4(1);vec3 along=vec3(0);
 // A scanned object: colour and relief come from its own pictures.
 if(useMap==5.){vec4 C=texture(map,u,lod);
#ifdef CUT
if(C.a<(ty==14.?.16+.68*fract(52.9829189*fract(dot(gl_FragCoord.xy+turn,vec2(.06711056,.00583715)))):.5))discard;
#endif
col=pow(C.rgb,vec3(2.2))*tint;if(ty==14.||dry>0.)col*=c;vec3 q=texture(NR,u,lod).rgb,x=cross(dFdy(w),N),y=cross(N,dFdx(w));r=clamp(q.b,max(.05,glow),1.);vec2 du=dFdx(u),dv=dFdy(u);vec3 A=x*du.x+y*dv.x,B=x*du.y+y*dv.y;along=B;N=normalize(N+(A*(q.x*2.-1.)+B*(q.y*2.-1.))*inversesqrt(max(max(dot(A,A),dot(B,B)),1e-20)));}
 else if(useMap>0.){t=texture(map,u,lod);if(useMap==1.){if(bump==9.){o=vec4(pow(t.rgb,vec3(2.2))*tint*glow,alpha);return;}col=vec3(.004);em=pow(t.rgb,vec3(2.2))*glow;r=.16;if(bump==4.)em*=.12+1.1*pow(max(dot(N,E),0.),1.6);}else col*=pow(t.rgb,vec3(2.2));}
 vec3 F0=mix(vec3(.04),col,m),own=col;float vis=1.;
 // Light worked out beforehand for every point of this piece. Its relief still catches it: brighter where it faces the light around it.
 if(dry>0.&&m<.5&&(useMap==5.||k.z<=0.)){float e=1.;if(GA.w>0.){vec3 p=w+Ng*GA.w;e=clamp(dot(gi(p,N),vec3(1))/max(dot(gi(p,Ng),vec3(1)),1e-4),.3,1.9);}em+=col*e;col=vec3(0);}vec3 q=s.xyz/s.w*.5+.5;
 // The sun's shadow: sharp where it starts, softer the further it falls.
 if(shade>0.&&sunC.r+sunC.g>.002&&dot(N,sunD)>(wrap.r>0.?-.4:0.)&&all(greaterThan(q,vec3(0)))&&all(lessThan(q,vec3(1)))){float a=fract(52.9829189*fract(dot(gl_FragCoord.xy+turn,vec2(.06711056,.00583715))))*6.28,z=q.z-.0011,b=0.,h=0.;for(int i=0;i<6;i++){float f=sqrt((float(i)+.5)/6.)*.009;a+=2.4;float d=texture(SR,q.xy+vec2(cos(a),sin(a))*f).r;if(d<z){b+=d;h+=1.;}}
  if(h>5.5&&z-b/h>.02)vis=0.;else if(h>0.){float R=clamp((z-b/h)*3.*soft,.0009,.011);vis=0.;for(int i=0;i<8;i++){float f=sqrt((float(i)+.5)/8.)*R;a+=2.4;vis+=texture(sh,vec3(q.xy+vec2(cos(a),sin(a))*f,z));}vis/=8.;}}
 if(wrap.r<=0.)vis*=smoothstep(0.,useMap==5.?.34:.12,dot(Ng,sunD)); // Relief alone cannot catch sun that its surface is turned away from.
 vec3 L=lit(N,E,sunD,col,F0,r,m)*sunC*vis;
 for(int i=0;i<4;i++){vec3 d=LP[i].xyz-w;float l=length(d);if(LP[i].w>0.)L+=lit(N,E,d/l,col,F0,r,m)*LC[i]/(1.+l*l*LP[i].w);}
 if(ty==14.){vec3 T=normalize(along);L+=strand(T,N,E,sunD,own)*sunC*vis;for(int i=0;i<4;i++){vec3 d=LP[i].xyz-w;float l=length(d);if(LP[i].w>0.)L+=strand(T,N,E,d/l,own)*LC[i]/(1.+l*l*LP[i].w);}}
 float nv=max(dot(N,E),0.);vec4 a4=r*vec4(-1.,-.0275,-.572,.022)+vec4(1.,.0425,1.04,-.04);float a0=min(a4.x*a4.x,exp2(-9.28*nv))*a4.x+a4.y;vec2 ab=vec2(-1.04,1.04)*a0+a4.zw;
 vec3 R=reflect(-E,N),amb,sp=vec3(0);if(GA.w>0.){vec3 p=w+Ng*GA.w;amb=gi(p,N);if(r<.85)sp=refl(R,r);if(r>.3)sp=mix(sp,gi(p,R),smoothstep(.3,.85,r));}else{sp=refl(R,r);amb=env(N,1.)*.9;if(CP.w<.5)sp*=mix(.55,1.,vis);}
 if(useMap==5.&&glow>0.)sp=min(sp,amb*1.6+.02); // Worn leather and cloth: a window never shows up in them as a hard glint.
 if(glass>0.){vec3 F=F0*ab.x+ab.y;o=vec4(L+sp*F*glass,max(alpha,F.g));return;}
 L+=amb*col*(1.-m)+sp*(F0*ab.x+ab.y);if(ty==3.||ty==8.)L+=col*amb*pow(1.-nv,3.)*1.1;
 L+=em+col*k.z*(useMap==1.?0.:1.)*glow;float f=1.-exp(-pow(length(eye-w)*fog,2.));o=vec4(mix(L,fogC,f),alpha*(useMap==2.?t.a:1.));}`;
  // The surfaces themselves, drawn once at the start. Red and green: relief. Blue: colour. Alpha: shine.
  const MA = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform float L,part;
float h(vec2 p,vec2 P){p=mod(p,P);return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
float v(vec2 p,vec2 P){vec2 i=floor(p),f=p-i;f=f*f*(3.-2.*f);return mix(mix(h(i,P),h(i+vec2(1,0),P),f.x),mix(h(i+vec2(0,1),P),h(i+1.,P),f.x),f.y);}
float V(vec2 p,vec2 P){return v(p*P,P);}float fb(vec2 p,vec2 P){float s=0.,a=.52;for(int i=0;i<5;i++){s+=a*V(p,P);P*=2.;a*=.5;}return s;}
vec2 cell(vec2 p,vec2 P){p*=P;vec2 i=floor(p),f=p-i;float a=9.,b=9.;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=vec2(x,y),q=g+vec2(h(i+g,P),h(i+g+7.3,P))-f;float d=dot(q,q);if(d<a){b=a;a=d;}else if(d<b)b=d;}return sqrt(vec2(a,b));}
vec3 wood(vec2 p){float b=fb(p,vec2(2,5)),g=.5+.5*sin(6.2832*(p.y*7.+b*3.4)),f=fb(p,vec2(5,110)),q=smoothstep(.62,.95,V(p,vec2(18,280)));return vec3(f*.9-q*.7,.3+.15*g*g+.27*f-.12*q,.4+.12*g+.35*q);}
vec3 H(vec2 p){
 if(L<.5)return wood(p);
 if(L<1.5){vec2 q=p*76.,f=fract(q)-.5;float e=step(1.,mod(floor(q.x)+floor(q.y),2.)),a=cos(f.x*3.1416),b=cos(f.y*3.1416),z=mix(a*(.6+.4*b),b*(.6+.4*a),e),t=fb(p,vec2(60));return vec3(z*.9+t*.7,.3+.2*z+.2*t,.5);}
 if(L<2.5){float y=p.y*8.,i=floor(y);vec2 q=vec2(fract(p.x+h(vec2(i,3),vec2(8,9))),fract(y));vec3 a=wood(vec2(q.x+i*.37,q.y/8.+h(vec2(i,5),vec2(8,9))));float g=smoothstep(0.,.022,min(q.y,1.-q.y))*smoothstep(0.,.0028,min(q.x,1.-q.x));return vec3(a.x*.5+g*2.4,a.y*(.76+.46*h(vec2(i,1),vec2(8,9)))*mix(.22,1.,g),mix(.95,a.z,g));}
 if(L<3.5)return vec3(fb(p,vec2(20))*1.+fb(p,vec2(70))*.6,.485+.03*fb(p,vec2(3)),.5);
 if(L<4.5){vec2 a=cell(p,vec2(30)),b=cell(p,vec2(75));float z=smoothstep(.02,.32,a.y-a.x)*.7+smoothstep(.02,.3,b.y-b.x)*.3;return vec3(z*1.1,.36+.16*z,.68-.3*z);}
 if(L<5.5){float t=V(p,vec2(70))*.55+V(p,vec2(150))*.45,a=fb(p,vec2(4));return vec3(t*2.,.2+.5*t+.1*a,.5);}
 if(L<6.5){float a=fb(p,vec2(4)),b=fb(p,vec2(48)),q=smoothstep(.76,.94,V(p,vec2(64)));return vec3(b*1.5-q*1.4,.3+.24*a+.18*b-.14*q,.25+.5*a);}
 if(L<7.5){float a=V(p,vec2(3,380)),b=fb(p,vec2(4)),q=smoothstep(.985,1.,V(p+b*.06,vec2(7,150)));return vec3(a*.5-q*2.,.48+.04*a,.2+.6*b+.3*q);}
 vec2 a=cell(p,vec2(34));float z=smoothstep(0.,.3,a.y-a.x),b=fb(p,vec2(9));return vec3(z*.8+b*.8,.42+.05*z+.07*b,.4+.2*b);}
void main(){float e=1./1024.;vec3 a=H(u);vec2 g=vec2(a.x-H(u+vec2(e,0)).x,a.x-H(u+vec2(0,e)).x);o=part>.5?vec4(vec3(sqrt(clamp(a.y,0.,1.)*.5)),1.):vec4(clamp(g*1.4,-1.,1.)*.5+.5,clamp(a.z,0.,1.),1.);}`;
  // A sky with sun, haze, clouds and stars, unrolled into one wide picture.
  const SK = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform vec3 sun,zen,hor,low,hot,lit,dim;uniform float cover,stars;
float h(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}float v(vec2 p){vec2 i=floor(p),f=p-i;f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
float fb(vec2 p){float s=0.,a=.5;for(int i=0;i<7;i++){s+=a*v(p);p=mat2(1.6,1.2,-1.2,1.6)*p+3.1;a*=.5;}return s;}
float cl(vec2 p){float n=fb(p*.5+7.),m=fb(p*1.9+n*2.4);return smoothstep(1.-cover,1.-cover+.34,n*.66+m*.42);}
void main(){float a=(u.x-.5)*6.28318,b=(1.-u.y)*3.14159;vec3 d=vec3(cos(a)*sin(b),cos(b),sin(a)*sin(b));float y=d.y,g=max(dot(d,sun),0.);vec3 c=mix(hor,zen,pow(clamp(y,0.,1.),.46));c+=hot*(pow(g,4.)*.4*exp(-abs(y-.02)*6.)+pow(g,30.)*.55+pow(g,500.)*4.+smoothstep(.99985,.99993,g)*60.);
 if(stars>0.&&y>0.){vec2 p=vec2(a*sin(b),b)*190.;float q=h(floor(p));c+=stars*step(.9965,q)*smoothstep(.45,.0,length(fract(p)-.5))*(.4+2.*fract(q*917.))*smoothstep(0.,.3,y);}
 if(y>.004){vec2 p=d.xz/(y+.075),l=normalize(sun.xz+1e-4)*.2;float q=cl(p),e=cl(p+l),f=cl(p+l*2.4),z=clamp(1.-e*.62-f*.38,0.,1.);vec3 x=mix(dim,lit,z*z*.75+z*.25)+hot*pow(g,6.)*(1.-q*.8)*.9;c=mix(c,x,q*smoothstep(.004,.13,y)*.96);}
 c=mix(c,hor+hot*pow(g,8.)*.5,exp(-max(y,0.)*22.)*.6);c=mix(c,low,smoothstep(.0,-.05,y));o=vec4(c,1.);}`;
  // Light shafts: walks from the eye to what it sees and counts how much of the air on the way is in the sun.
  const SH = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;precision highp sampler2DShadow;in vec2 u;out vec4 o;uniform sampler2D Z;uniform sampler2DShadow sh;uniform mat4 IV,SM;uniform vec3 eye;uniform vec2 k,F;uniform float reach,turn;
void main(){vec4 p=IV*vec4(vec3(u,texture(Z,min(u*k,k-.5/F)).r)*2.-1.,1.);vec3 e=p.xyz/p.w-eye;float l=min(length(e),reach),a=fract(52.98*fract(dot(gl_FragCoord.xy+turn,vec2(.0671,.00584)))),t=0.;e=normalize(e)*l;for(int i=0;i<18;i++){vec4 q=SM*vec4(eye+e*((float(i)+a)/18.),1.);vec3 v=q.xyz*.5+.5;if(all(greaterThan(v,vec3(0)))&&all(lessThan(v,vec3(1))))t+=texture(sh,v-vec3(0,0,.001));}o=vec4(vec3(t/18.*l),1.);}`;
  const SV = `#version 300 es
layout(location=0) in vec3 P;layout(location=5) in vec4 I;uniform mat4 VP,M;void main(){gl_Position=VP*M*vec4(P*I.w+I.xyz,1.);}`;
  const SF = `#version 300 es
precision mediump float;void main(){}`;
  const PV = `#version 300 es
out vec2 u;void main(){u=vec2(gl_VertexID&1,gl_VertexID>>1)*2.;gl_Position=vec4(u*2.-1.,0,1);}`;
  const AO = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform sampler2D D;uniform vec4 Q;uniform vec2 S,k,F;uniform float R,turn;
vec3 pos(vec2 p){float z=texture(D,min(p*k,k-.5/F)).r*2.-1.,d=Q.w/(z+Q.z);return vec3((p*2.-1.)*d/Q.xy,-d);}
void main(){vec3 p=pos(u);vec3 N=normalize(cross(dFdx(p),dFdy(p)));float a=fract(52.98*fract(dot(gl_FragCoord.xy+turn,vec2(.0671,.00584))))*6.28,s=0.,rad=R*Q.y/-p.z*.5;for(int i=0;i<10;i++){a+=2.4;float f=sqrt((float(i)+.5)/10.);vec3 q=pos(u+vec2(cos(a),sin(a))*f*min(rad,.14)*vec2(S.y/S.x,1.))-p;float l=length(q);s+=max(dot(N,q)/max(l,1e-4)-.12,0.)*smoothstep(R*1.6,R*.2,l);}o=vec4(vec3(clamp(1.-s/10.*2.1,0.,1.)),1.);}`;
  const BL = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform sampler2D D;uniform vec2 S,k,F;uniform float cut,n;void main(){vec3 s=vec3(0);
 // First only the bright parts, at a quarter of the size. The other passes blur that.
 if(cut>0.){for(int y=0;y<2;y++)for(int x=0;x<2;x++){vec3 c=texture(D,u+(vec2(x,y)*2.-1.)/F).rgb;c=min(c/max(1.-max(c.r,max(c.g,c.b)),.004),vec3(14.));s+=c*smoothstep(cut,cut*2.2,max(c.r,max(c.g,c.b)));}o=vec4(s/4.,1.);return;}
 float t=0.;for(int i=-6;i<=6;i++){float g=exp(-float(i*i)/14.);vec3 c=min(texture(D,min((u+S*float(i))*k,k-.5*n/F)).rgb,vec3(14.));s+=c*g;t+=g;}o=vec4(s/t,1.);}`;
  // Out-of-focus blur: near things spill over what is behind them, never the other way round.
  const DF = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform sampler2D D,Z;uniform vec2 S,Q,k,F;uniform float focus,lens,turn;
vec2 at(vec2 p){return min(p*k,k-.5/F);}float far(vec2 p){return Q.y/(texture(Z,at(p)).r*2.-1.+Q.x);}float soft(float d){return min(abs(d-focus)/d*lens,.016)*S.y;}
// A sharp thing leaves its place to whatever lies behind it, so its colour never leaks into the blur around it. Alpha: how much a nearer blurred thing covers this place.
void main(){float d=far(u),m=soft(d),R=.016*S.y,a=fract(52.9829189*fract(dot(gl_FragCoord.xy+turn,vec2(.06711056,.00583715))))*6.2832,own=smoothstep(.05,.24,m/R),t=.01+own,n=0.;vec3 c=min(texture(D,at(u)).rgb,vec3(9.))*t;
 for(int i=0;i<TAPS;i++){a+=2.39996;float r=sqrt((float(i)+.5)/float(TAPS))*R;vec2 q=u+vec2(cos(a),sin(a))*r/S;float e=far(q),b=soft(e),w;if(e>d)w=mix(.2*smoothstep(.05,.24,b/R),smoothstep(r-1.,r+1.,min(b,m*2.)),own);else{w=smoothstep(r-1.,r+1.,b);if(e<d*.98)n+=w;}c+=min(texture(D,at(q)).rgb,vec3(9.))*w;t+=w;}o=vec4(c/t,smoothstep(0.,.3,n/float(TAPS)));}`;
  // Smooths the grain of the two passes above, four by four pixels at a time.
  const SM = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform sampler2D D;uniform vec2 k,F;void main(){vec4 s=vec4(0);for(int y=0;y<2;y++)for(int x=0;x<2;x++)s+=texture(D,min(u*k+(vec2(x,y)*2.-1.5)*2./F,k-1./F));o=s/4.;}`;
  // Gets a frame ready to be added to the ones before it: focus, corners and light shafts go on, and for every place it notes the range of colours around it and where it was a frame ago.
  const PRE = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;layout(location=0) out vec4 o;layout(location=1) out vec4 low;layout(location=2) out vec4 high;layout(location=3) out vec4 way;uniform sampler2D D,Z,A,DF,VO;uniform vec2 k,F,S,J,Q;uniform mat4 RP;uniform vec3 mist;uniform float ao,focus,lens;
vec3 sq(vec3 c){c=min(c,vec3(3e4));return c/(1.+max(c.r,max(c.g,c.b)));}
float own(vec2 e){float d=Q.y/(texture(Z,min((gl_FragCoord.xy+e)/F,k-.5/F)).r*2.-1.+Q.x);return smoothstep(.05,.24,min(abs(d-focus)/d*lens,.016)/.016);}
void main(){ivec2 c=ivec2(gl_FragCoord.xy),top=ivec2(S)-1,bi=c;vec2 q=gl_FragCoord.xy/F;float oc=1.,z0=1.,calm=1.,blur=0.;vec3 add=vec3(0),far=vec3(0),mid=vec3(0),m=vec3(0),v=vec3(0),lo=vec3(9),hi=vec3(0);
 if(ao>0.)oc=mix(1.,texture(A,min(q,k-1./F)).r,ao);if(mist.r>0.)add=texture(VO,min(q,k-2./F)).r*mist;
 // Camera focus: only what is at the right distance is sharp.
 if(lens>0.){vec4 b=texture(DF,min(q,k-1./F));blur=max((own(vec2(0))+own(vec2(-.7,-.7))+own(vec2(.7,.7)))/3.,b.a);far=b.rgb;}
 for(int n=0;n<5;n++){ivec2 i=clamp(c+(n<1?ivec2(0):n<3?ivec2(n*2-3,0):ivec2(0,n*2-7)),ivec2(0),top);vec4 t=texelFetch(D,i,0);vec3 s=sq(mix(t.rgb,far,blur)*oc+add);if(n<1)mid=s;m+=s;v+=s*s;lo=min(lo,s);hi=max(hi,s);calm=min(calm,t.a);float z=texelFetch(Z,i,0).r;if(z<z0){z0=z;bi=i;}}
 m/=5.;vec3 dev=sqrt(max(v/5.-m*m,0.))*1.4;o=vec4(mid,1.);low=vec4(max(lo,m-dev)-.002,calm);high=vec4(min(hi,m+dev)+.002,1.);vec2 b=(vec2(bi)+.5-J)/S;vec4 r=RP*vec4(b*2.-1.,z0*2.-1.,1.);way=vec4(r.xy/r.w*.5+.5-b,(z0*2.-1.+Q.x)/Q.y,1.);}`;
  // Things that move by themselves say where each of their points was a frame ago, so their earlier frames can be used too. At an edge the nearer thing decides.
  const WV = `#version 300 es
layout(location=0) in vec3 P;layout(location=5) in vec4 I;layout(location=7) in vec4 I0;uniform mat4 VP,CP,OP,M,OM;uniform float many;out vec4 a,b;void main(){vec4 q=M*vec4(P*I.w+I.xyz,1.),l=mix(I,I0,many);a=CP*q;b=OP*(OM*vec4(P*l.w+l.xyz,1.));gl_Position=VP*q;}`, WF = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec4 a,b;out vec4 o;void main(){o=vec4((b.xy/b.w-a.xy/a.w)*.5,1.004/a.w,1.);}`;
  // Adds this frame to the ones before it. Every frame looks from a hair's breadth away, so together they show far more detail than one.
  const TA = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform sampler2D D,L,HI,MO,P;uniform vec2 k,F,S,J,G;uniform float keep,rest;
// The picture so far, read sharply at any place.
vec4 past(vec2 p){vec2 x=p*G,c=floor(x-.5)+.5,f=x-c,a=f*(-.5+f*(1.-.5*f)),b=1.+f*f*(-2.5+1.5*f),d=f*(.5+f*(2.-1.5*f)),e=f*f*(-.5+.5*f),w=b+d,l=(c-1.)/G,m=(c+d/w)/G,h=(c+2.)/G;
 vec4 s=texture(P,vec2(m.x,l.y))*w.x*a.y+texture(P,vec2(l.x,m.y))*a.x*w.y+texture(P,m)*w.x*w.y+texture(P,vec2(h.x,m.y))*e.x*w.y+texture(P,vec2(m.x,h.y))*w.x*e.y;return clamp(s/(w.x*a.y+a.x*w.y+w.x*w.y+e.x*w.y+w.x*e.y),0.,1.);}
// A thing that moves by itself has no earlier frames to lean on: its edges are smoothed along their own direction (the idea of FXAA).
vec3 at(vec2 p){return texture(D,min(p,k-.5/F)).rgb;}float Y(vec3 c){return dot(c,vec3(.3,.59,.11));}
vec3 edge(vec2 p){vec2 e=1./F;vec3 m=at(p);float M=Y(m),A=Y(at(p-e)),B=Y(at(p+vec2(e.x,-e.y))),C=Y(at(p+vec2(-e.x,e.y))),E=Y(at(p+e)),l=min(M,min(min(A,B),min(C,E))),h=max(M,max(max(A,B),max(C,E)));if(h-l<max(.02,h*.09))return m;
 vec2 r=vec2(C+E-A-B,A+C-B-E);r=clamp(r/(min(abs(r.x),abs(r.y))+max((A+B+C+E)*.03,.008)),-7.,7.)*e;vec3 n=.5*(at(p-r/6.)+at(p+r/6.)),w=n*.5+.25*(at(p-r*.5)+at(p+r*.5));float y=Y(w);return y<l||y>h?n:w;}
void main(){vec2 q=u*S+J,c=floor(q)+.5,d=(c-q)*G/S,t=min(q/F,k-.5/F),mo;vec3 near=texture(MO,min(c/F,k-.5/F)).xyz;vec4 lo=texture(L,t);if(lo.a<.99)for(int i=0;i<4;i++){vec3 v=texture(MO,min((c+vec2(i&1,i>>1)*2.-1.)/F,k-.5/F)).xyz;if(v.z>near.z)near=v;}mo=near.xy;vec2 h=u+mo;float W=exp(-1.7*dot(d,d))+1e-3;
 if(keep<.5||any(lessThan(h,vec2(0)))||any(greaterThan(h,vec2(1)))){o=vec4(texture(D,t).rgb,0.);return;}
 // Where nothing moves the frames simply add up. Where something does, what came before must fit what is seen now.
 float sp=length(mo*G);vec4 H=sp<.02?texture(P,h):past(h);float age=lo.a<.99?0.:min(1.,H.a+.05),free=(1.-smoothstep(.02,.3,sp))*smoothstep(.3,1.,age)*rest;
 vec3 now=texture(D,min((c+(q-c)*mix(1.,.25,min(age*4.,1.)))/F,k-.5/F)).rgb,old=free>.999?H.rgb:mix(clamp(H.rgb,lo.rgb,texture(HI,t).rgb),H.rgb,free);
 float a=max(mix(.17,.09,free)*W,.012);if(lo.a>.99)a=max(a,W/(1.+age*20.));if(lo.a<.45){now=edge(t);a=mix(.42,a,lo.a/.45);}o=vec4(mix(old,now,a),age);}`;
  const FX = `#version 300 es
precision highp float;precision highp int;precision highp sampler2D;in vec2 u;out vec4 o;uniform sampler2D D,B,B2;uniform vec3 cool,warm;uniform float bloom,expo,alpha,time,vig;uniform vec2 k,F,G;uniform vec4 warp;
vec2 at(float n){return min((u*warp.xy+warp.zw)*k,k-.5*n/F);}vec3 pick(vec2 o){return texture(D,u*warp.xy+warp.zw+o/G).rgb;}
vec3 crisp(){vec3 C=pick(vec2(0)),a=pick(vec2(0,-1)),b=pick(vec2(0,1)),e=pick(vec2(1,0)),w=pick(vec2(-1,0)),lo=min(C,min(min(a,b),min(e,w))),hi=max(C,max(max(a,b),max(e,w)));C=clamp(C+(C*4.-a-b-e-w)*.3,mix(lo,C,-.15),mix(hi,C,-.15));C=max(C,0.);return C/max(1.-max(C.r,max(C.g,C.b)),.004);}
void main(){vec3 c=crisp();
 c+=(texture(B,at(4.)).rgb*.6+texture(B2,at(14.)).rgb*.8)*bloom;vec2 q=u-.5;c*=1.-vig*dot(q,q)*1.3;c*=expo;c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14);c=pow(clamp(c,0.,1.),vec3(1./2.2));c*=mix(cool,warm,smoothstep(0.,.75,dot(c,vec3(.3,.59,.11))));c+=(fract(sin(dot(gl_FragCoord.xy+time,vec2(12.9,78.2)))*43758.5)-.5)*.014;o=vec4(c*alpha,alpha);}`;

  function make(canvas, { ao = true, shadow = 2048, pixels = 3.1e6 } = {}) {
    const gl = canvas.getContext("webgl2", { antialias: false, alpha: false, depth: false, powerPreference: "high-performance" }), tell = (m) => { if (parent !== window) parent.postMessage(m, "*"); }; if (!gl) { tell({ failed: 1 }); return null; }
    canvas.addEventListener("webglcontextlost", (e) => { e.preventDefault(); tell({ lost: 1 }); }); // The shell opens the chapter again.
    const hdr = !!gl.getExtension("EXT_color_buffer_float") || !!gl.getExtension("EXT_color_buffer_half_float"), phone = matchMedia("(pointer: coarse)").matches;
    // Programs are made side by side: nobody waits for one until its first use.
    const program = (v, f) => { const p = gl.createProgram(), parts = [[gl.VERTEX_SHADER, v], [gl.FRAGMENT_SHADER, f]].map(([t, s]) => { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x); gl.attachShader(p, x); return x; }); gl.linkProgram(p); let names = null;
      return { p, get u() { if (names) return names; if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(parts.map((x) => gl.getShaderInfoLog(x)).join(" ") || "no program"); names = {}; for (let i = 0; i < gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i++) { const n = gl.getActiveUniform(p, i).name.replace("[0]", ""); names[n] = gl.getUniformLocation(p, n); } return names; } }; };
    const solid = program(VS, FS), leafy = program(VS, FS.replace("\n", "\n#define CUT\n")), cast = program(SV, SF), aoP = program(PV, AO), blur = program(PV, BL), fx = program(PV, FX), ready = program(PV, PRE), add = program(PV, TA), lensP = program(PV, DF.replace(/TAPS/g, phone ? "8" : "10")), calm = program(PV, SM), shaft = program(PV, SH), trail = program(WV, WF), none = gl.createVertexArray();
    const texture = (w, h, inner, format, type, filter = gl.LINEAR) => { const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t); gl.texImage2D(gl.TEXTURE_2D, 0, inner, w, h, 0, format, type, null); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, filter], [gl.TEXTURE_MAG_FILTER, filter], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v); return t; };
    const frame = (...parts) => { const f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); for (const [where, t, rb] of parts) rb ? gl.framebufferRenderbuffer(gl.FRAMEBUFFER, where, gl.RENDERBUFFER, t) : gl.framebufferTexture2D(gl.FRAMEBUFFER, where, gl.TEXTURE_2D, t, 0); return f; };
    for (const [unit, compare] of [[8, 1], [9, 0]]) { const q = gl.createSampler(); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, compare ? gl.LINEAR : gl.NEAREST], [gl.TEXTURE_MAG_FILTER, compare ? gl.LINEAR : gl.NEAREST], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_COMPARE_MODE, compare ? gl.COMPARE_REF_TO_TEXTURE : gl.NONE]]) gl.samplerParameteri(q, k, v); gl.bindSampler(unit, q); }
    // One picture of the shadows for each scene on screen.
    const dark = () => { const t = texture(shadow, shadow, gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT); return { t, base: t, f: frame([gl.DEPTH_ATTACHMENT, t]), rest: NaN, drawn: NaN, top: null }; }, darks = [dark()]; let dim = darks[0];
    const blank = texture(1, 1, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), grain = gl.createTexture(); gl.bindTexture(gl.TEXTURE_3D, grain); { const n = 64 ** 3 * 4, d = new Uint8Array(n); let q = 77; for (let i = 0; i < n; i++) { q = Math.imul(q ^ q >>> 15, 0x2c1b3c6d) + 0x9e3779b9 | 0; d[i] = q >>> 11; } gl.texImage3D(gl.TEXTURE_3D, 0, gl.RGBA8, 64, 64, 64, 0, gl.RGBA, gl.UNSIGNED_BYTE, d); for (const f of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_3D, f, gl.LINEAR); }
    const slant = gl.getExtension("EXT_texture_filter_anisotropic"), side = phone ? 512 : 1024, LY = [0, 0, 0, 1, 0, 2, 3, 4, 5, 6, 7, 8, 0, 9], SC = [1, 1, 0.9, 0.1, 1, 1.7, 0.7, 0.3, 0.32, 1.5, 0.5, 0.045, 0.9, 2], ST = [0, 0, 0.5, 1.1, 0, 0.8, 0.35, 1.2, 1.7, 1.1, 0.2, 0.5, 0.5, 1], RS = [0, 0, 0.3, 0.1, 0, 0.45, 0.1, 0.35, 0.1, 0.5, 0.4, 0.3, 0.3, 0.5], A2 = gl.TEXTURE_2D_ARRAY;
    const mats = [0, 1].map(() => { const t = gl.createTexture(); gl.bindTexture(A2, t); gl.texStorage3D(A2, Math.log2(side) + 1, gl.RGBA8, side, side, 10); gl.texParameteri(A2, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); if (slant) gl.texParameterf(A2, slant.TEXTURE_MAX_ANISOTROPY_EXT, 8); return t; }), finish = () => mats.forEach((t) => { gl.bindTexture(A2, t); gl.generateMipmap(A2); });
    { const q = program(PV, MA), f = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.viewport(0, 0, side, side); gl.useProgram(q.p); gl.bindVertexArray(none); for (let i = 0; i < 20; i++) { gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, mats[i % 2], 0, i >> 1); gl.uniform1f(q.u.L, i > 17 ? 6 : i >> 1); gl.uniform1f(q.u.part, i % 2); gl.drawArrays(gl.TRIANGLES, 0, 3); } gl.deleteFramebuffer(f); gl.deleteProgram(q.p); finish(); }
    // Pictures are unpacked in the background, already upside down as the graphics card wants them.
    const open = async (src, size, { w, h, alpha } = {}) => {
      try { const at = src.indexOf(","), b = bytes(src.slice(at + 1)), im = await createImageBitmap(new Blob([b], { type: src.slice(5, src.indexOf(";")) }), { imageOrientation: "flipY", premultiplyAlpha: alpha ? "premultiply" : "none", colorSpaceConversion: "none", ...(size || w ? { resizeWidth: size || w, resizeHeight: size || h, resizeQuality: "high" } : {}) }); im.turned = true; return im; } catch {
        return new Promise((ok) => { const im = new Image(); im.onload = () => { im.alpha = alpha; if (!size) return ok(im); const c = document.createElement("canvas"); c.width = c.height = size; c.getContext("2d").drawImage(im, 0, 0, size, size); ok(c); }; im.onerror = () => ok(null); im.src = src; }); }
    };
    // Once the graphics card has its copy, the unpacked picture is let go: on a phone they add up.
    const free = (im) => im?.close?.();
    let sizes = 0;
    // Photographed surfaces take the place of the drawn ones as soon as they have loaded.
    async function surfaces(pack) {
      await Promise.all(Object.entries(pack).map(async ([name, q]) => { const k = KIND[name], im = await Promise.all([open(q.n, side), open(q.c, side)]); if (!im[0] || !im[1]) return; im.forEach((x, i) => { gl.bindTexture(A2, mats[i]); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, !x.turned); gl.texSubImage3D(A2, 0, 0, 0, LY[k], side, side, 1, gl.RGBA, gl.UNSIGNED_BYTE, x); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false); free(x); }); for (const j of name === "wood" ? [2, 12] : [k]) { SC[j] = q.size; ST[j] = 1.5; RS[j] = 0.8; } })); sizes++; finish();
    }
    // A scanned object from web/world/pack: gives back items to place with m.
    async function model(parts) {
      const pics = {}, pic = (p, k) => { const from = typeof p[k] === "number" ? p[k] : parts.indexOf(p); return pics[k + from] ||= open(parts[from][k]).then((im) => ({ im, map: picture(im, true, true) })); }; // Parts that share a picture point to it by number.
      const all = await Promise.all(parts.map(async (p) => { const b = bytes(p.d).buffer, n = p.n, P = new Uint16Array(b, 0, n * 3), U = new Uint16Array(b.slice(n * 6, n * 10)), N = new Int8Array(b, n * 10, n * 3), K = new Uint8Array(b, n * 13, n), C = new Uint8Array(b, n * 14, n * 3), I = new (p.big ? Uint32Array : Uint16Array)(b.slice(n * 17)), v = new Float32Array(n * 14);
        for (let i = 0; i < n; i++) { const o = i * 14; for (let a = 0; a < 3; a++) { v[o + a] = p.lo[a] + (p.hi[a] - p.lo[a]) * P[i * 3 + a] / 65535; v[o + 3 + a] = N[i * 3 + a] / 127; v[o + 6 + a] = (C[i * 3 + a] / 255) ** 2.2; } v[o + 9] = 0.6; v[o + 10] = K[i] / 255; for (let a = 0; a < 2; a++) v[o + 12 + a] = p.ul[a] + (p.uh[a] - p.ul[a]) * U[i * 2 + a] / 65535; }
        const m = mesh({ v, i: I }); m.raw = { v, i: I }; if (p.glass) return { mesh: m, glass: 1, alpha: 0.04, cast: false }; const [{ im: c, map }, { map: nr }] = await Promise.all([pic(p, "c"), pic(p, "r")]); const k = document.createElement("canvas"); k.width = k.height = 64; const g = k.getContext("2d", { willReadFrequently: true }); g.drawImage(c, 0, 0, 64, 64); const e = g.getImageData(0, 0, 64, 64).data, mean = [0, 0, 0]; let cut = false; for (let i = 0; i < e.length; i += 4) { if (e[i + 3] < 120) cut = true; for (let a = 0; a < 3; a++) mean[a] += (e[i + a] / 255) ** 2.2 / 4096; } return { mesh: m, mean, cut, map, nr, mapKind: 5 }; })); for (const q of Object.values(pics)) free((await q).im); return all;
    }
    // A photographed sky all round, or a strip of a drawn view from web/world/pack: part is [left, right, down, up] in degrees, near the trees that stand closer.
    const photoSky = async (src) => { if (!src.part) { const im = await open(src), one = picture(im); free(im); return one; } const [l, r, d, u] = src.part.map((v) => v * Math.PI / 180), k = phone ? 0.5 : 1, load = async (url, alpha) => { const im = await open(url, 0, { w: src.size[0] * k, h: src.size[1] * k, alpha }), one = picture(im, true); free(im); return one; }, [one, near] = await Promise.all([load(src.url), src.near && load(src.near, true)]); return Object.assign(one, { part: [l, r - l, d, u - d], deep: src.deep, near }); };
    const noCube = gl.createTexture(); gl.bindTexture(gl.TEXTURE_CUBE_MAP, noCube); gl.texStorage2D(gl.TEXTURE_CUBE_MAP, 1, gl.RGBA8, 1, 1);
    // W, H: room for the sharpest picture (a multiple of 28, so every smaller copy fits exactly). cw, ch: the page's own pixels.
    let T = null, W = 0, H = 0, cw = 0, ch = 0, count = 0; const slots = [], halton = (i, b) => { let f = 1, r = 0; while (i > 0) { f /= b; r += f * (i % b); i = Math.floor(i / b); } return r; }, nudge = Array.from({ length: 32 }, (_, i) => [halton(i + 1, 2) - 0.5, halton(i + 1, 3) - 0.5]);
    // The frames so far of one scene. Two scenes can be on screen at once while one fades into the other.
    function slot(key) {
      let s = slots.find((x) => x.key === key); if (!s) { if (slots.length < 2) { s = { id: slots.length, pair: [0, 1].map(() => { const t = texture(cw, ch, ...T.cf); return { t, f: frame([gl.COLOR_ATTACHMENT0, t]) }; }), dark: darks[slots.length] ||= dark() }; slots.push(s); } else s = slots[0].seen < slots[1].seen ? slots[0] : slots[1]; Object.assign(s, { key, VP: null, n: 0 }); }
      s.seen = ++count; return s;
    }
    // A number that changes when a thing moves, changes colour or shows a new picture.
    const sum = (i) => { let v = (i.mesh.stamp || 0) * 5 + (i.map && i.map.stamp || 0) * 7 + (i.alpha ?? 1) * 3.1 + (i.glow ?? 1) * 0.37 + (i.bump || 0); const m = i.m || still, t = i.tint; for (let j = 0; j < 15; j++) v = v * 1.37 + m[j]; return t ? v + t[0] * 1.3 + t[1] * 1.7 + t[2] * 2.3 : v; };
    const times = (a, b) => { const o = []; for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) o.push(a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]); return o; }, same = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
    function size() {
      const d = Math.min(devicePixelRatio || 1, 2, Math.sqrt(pixels / Math.max(1, canvas.clientWidth * canvas.clientHeight))); let w = Math.max(2, Math.round(canvas.clientWidth * d)), h = Math.max(2, Math.round(canvas.clientHeight * d)); if (w !== cw || h !== ch) { cw = canvas.width = w; ch = canvas.height = h; for (const s of slots.splice(0)) for (const q of s.pair) { gl.deleteTexture(q.t); gl.deleteFramebuffer(q.f); } }
      // The working pictures are only as big as they need to be: this kind of graphics card pays for the empty part too.
      w = Math.ceil(cw * scale / 28) * 28; h = Math.ceil(ch * scale / 28) * 28; if (T && w <= W && h <= H && w > W * 0.9 && h > H * 0.9) return;
      W = w; H = h; if (T) { T.t.forEach((t) => gl.deleteTexture(t)); T.r.forEach((r) => gl.deleteRenderbuffer(r)); T.f.forEach((f) => gl.deleteFramebuffer(f)); }
      const cf = hdr ? [gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT] : [gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE], samples = 0, rb = (f) => { const r = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, r); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, f, w, h); return r; };
      const rc = samples && rb(cf[0]), rd = samples && rb(gl.DEPTH_COMPONENT24), col = texture(w, h, ...cf), dep = texture(w, h, gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, gl.NEAREST), at2 = texture(w / 2, h / 2, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), at3 = texture(w / 2, h / 2, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), b = [4, 4, 4, 14, 14, 4, 14].map((s) => { const t = texture(w / s, h / s, ...cf); return { t, s, f: frame([gl.COLOR_ATTACHMENT0, t]) }; });
      const rs = frame([gl.COLOR_ATTACHMENT0, col], [gl.DEPTH_ATTACHMENT, dep]);
      T = { rs, ms: samples ? frame([gl.COLOR_ATTACHMENT0, rc, 1], [gl.DEPTH_ATTACHMENT, rd, 1]) : rs, ao: frame([gl.COLOR_ATTACHMENT0, at2]), ao2: frame([gl.COLOR_ATTACHMENT0, at3]), col, dep, at2, at3, b, cf }; T.t = [col, dep, at2, at3, ...b.map((x) => x.t)]; { const eight = [gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE], p = [cf, eight, eight, cf].map((f, i) => texture(w, h, ...f, i === 3 ? gl.NEAREST : gl.LINEAR)), a = p.map((_, i) => gl.COLOR_ATTACHMENT0 + i); T.pre = { p, a, f: frame(...p.map((t, i) => [a[i], t])) }; gl.bindFramebuffer(gl.FRAMEBUFFER, T.pre.f); gl.drawBuffers(a); T.t.push(...p); } T.r = samples ? [rc, rd] : []; T.f = [...new Set([T.ms, T.rs]), T.ao, T.ao2, T.pre.f, ...b.map((x) => x.f)];
    }
    // A shape on the graphics card. `many` makes room for copies: place 3, size 1, tint 3, glow 1 each.
    // cell: also makes a light copy, for when a cell of that many metres is smaller than a point on the screen.
    function mesh(s, many = 0, cell = 0) {
      const a = gl.createVertexArray(); gl.bindVertexArray(a); gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(s.v), gl.STATIC_DRAW);
      [3, 3, 3, 3, 2].reduce((o, n, i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, 56, o); return o + n * 4; }, 0);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint32Array(s.i), gl.STATIC_DRAW); let ib = null;
      let old = null; const aim = () => { for (const [l, o, b] of [[5, 0, ib], [6, 16, ib], [7, 0, old]]) { gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, 4, gl.FLOAT, false, 32, o); gl.vertexAttribDivisor(l, 1); } }; if (many) { [ib, old] = [0, 1].map(() => { const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, many * 32, gl.DYNAMIC_DRAW); return b; }); aim(); }
      gl.bindVertexArray(null); let ball = null; if (!many && s.v.length) { const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9], v = s.v; for (let o = 0; o < v.length; o += 14) for (let c = 0; c < 3; c++) { if (v[o + c] < lo[c]) lo[c] = v[o + c]; if (v[o + c] > hi[c]) hi[c] = v[o + c]; } ball = [0, 1, 2].map((c) => (lo[c] + hi[c]) / 2); ball.push(Math.hypot(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]) / 2); }
      const far = cell ? Object.assign(mesh(lite(s, cell), many), { cell }) : null; return { a, ball, far, n: s.i.length, many, count: many, shape: W3.keep ? { v: s.v, i: s.i } : null, fill(data, stay) { this.stamp = (this.stamp || 0) + 1; if (far) far.fill(data); if (stay) this.spots = data; if (W3.keep) this.copies = data.slice(); [ib, old] = [old, ib]; gl.bindVertexArray(a); aim(); gl.bindVertexArray(null); gl.bindBuffer(gl.ARRAY_BUFFER, ib); gl.bufferSubData(gl.ARRAY_BUFFER, 0, data); this.count = data.length / 8; } };
    }
    function picture(source, mip, wrap) { const t = texture(1, 1, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE); const one = { t, stamp: 1, stale: false, update() { this.stamp++; this.stale = true; }, seen: true, last: -1,
      // Is it worth painting again? Thirty times a second is plenty, and only while somebody can see it.
      due(t, always) { if (!always && !this.seen || Math.abs(t - this.last) < 0.031) return false; this.last = t; return true; }, load() { this.stale = false; gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, !source.turned); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, !!source.alpha); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, source); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); if (mip) { gl.generateMipmap(gl.TEXTURE_2D); if (slant) gl.texParameterf(gl.TEXTURE_2D, slant.TEXTURE_MAX_ANISOTROPY_EXT, 8); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); } if (wrap) for (const k of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, k, gl.REPEAT); } }; one.load(); return one; }
    const pictures = (shown, P, eye) => { for (const i of shown) if (i.map && i.map.stamp) i.map.seen = false; for (const i of shown) for (const p of [i.map, i.nr, i.map && i.map.near]) if (p && p.stamp && (p.stale || !p.seen) && near(i, P, eye)) { p.seen = true; if (p.stale) p.load(); } };
    const still = at(), zero4 = [0, 0, 0, 1];
    let plain = false; const drawMesh = (m) => { gl.bindVertexArray(m.a); if (m.many) { plain = false; gl.drawElementsInstanced(gl.TRIANGLES, m.n, gl.UNSIGNED_INT, 0, m.count); } else { if (!plain) { plain = true; gl.vertexAttrib4f(5, ...zero4); gl.vertexAttrib4f(6, 1, 1, 1, 1); } gl.drawElements(gl.TRIANGLES, m.n, gl.UNSIGNED_INT, 0); } };
    const bind = (unit, t, loc) => { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t); gl.uniform1i(loc, unit); };
    const put = (unit, kind, t, loc) => { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(kind, t); gl.uniform1i(loc, unit); };
    const sunView = (light) => { const D = V.norm(light.dir), c = light.at || [0, 0, 0], e = light.span || 4; return { D, SM: mul(flat(e, e, 0.1, e * 6), look(V.add(c, V.mul(D, e * 3)), c, Math.abs(D[1]) > 0.98 ? [0, 0, 1] : [0, 1, 0])) }; };
    // Whatever stands still keeps its shadow. Only what moves is drawn again, on top of a copy.
    function shadows(shown, light, SM, into = darks[0]) {
      dim = into; if (light.sun[0] + light.sun[1] <= 0.002) return;
      const texel = 2 * (light.span || 4) / shadow, rest = [], move = []; let a = 0, b = 0; for (const v of SM) a = a * 1.0000071 + v;
      for (const i of shown) if (i.cast !== false && (i.alpha ?? 1) > 0.5) { const m = i.m || still; let v = (i.mesh.stamp || 0) + i.mesh.n * 1e-3; for (let j = 0; j < 15; j++) v = v * 1.0000071 + m[j]; if ((i.calm ?? 99) > 24) { rest.push(i); a = a * 1.0000071 + v; } else { move.push(i); b = b * 1.0000071 + v; } }
      const paint = (list) => { gl.enable(gl.DEPTH_TEST); gl.disable(gl.BLEND); gl.viewport(0, 0, shadow, shadow); gl.useProgram(cast.p); gl.uniformMatrix4fv(cast.u.VP, false, SM); gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(2, 4); let was = null; for (const i of list) { const m = i.m || still; if (m !== was) gl.uniformMatrix4fv(cast.u.M, false, was = m); drawMesh(i.mesh.far && i.mesh.far.cell < texel * 2.2 ? i.mesh.far : i.mesh); } gl.disable(gl.POLYGON_OFFSET_FILL); };
      if (dim.rest !== a) { dim.rest = a; dim.drawn = NaN; gl.bindFramebuffer(gl.FRAMEBUFFER, dim.f); gl.clear(gl.DEPTH_BUFFER_BIT); paint(rest); }
      if (!move.length) { dim.t = dim.base; return; } if (!dim.top) { const t = texture(shadow, shadow, gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT); dim.top = { t, f: frame([gl.DEPTH_ATTACHMENT, t]) }; } dim.t = dim.top.t; if (dim.drawn === b) return; dim.drawn = b;
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, dim.f); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, dim.top.f); gl.blitFramebuffer(0, 0, shadow, shadow, 0, 0, shadow, shadow, gl.DEPTH_BUFFER_BIT, gl.NEAREST); gl.bindFramebuffer(gl.FRAMEBUFFER, dim.top.f); paint(move);
    }
    // Is it in view at all? Every shape knows the ball that holds it.
    function near(i, P, eye) {
      const b = i.mesh.ball; if (!b) { i.away = 0; const s = i.mesh.spots; if (s && i.mesh.far) { let g = 1e9; for (let k = 0; k < s.length; k += 8) g = Math.min(g, Math.hypot(s[k] - eye[0], s[k + 1] - eye[1], s[k + 2] - eye[2])); i.gap = g - (i.reach || 0); } return true; } const m = i.m || still, x = m[0] * b[0] + m[4] * b[1] + m[8] * b[2] + m[12], y = m[1] * b[0] + m[5] * b[1] + m[9] * b[2] + m[13], z = m[2] * b[0] + m[6] * b[1] + m[10] * b[2] + m[14], r = b[3] * Math.sqrt(Math.max(m[0] * m[0] + m[1] * m[1] + m[2] * m[2], m[4] * m[4] + m[5] * m[5] + m[6] * m[6], m[8] * m[8] + m[9] * m[9] + m[10] * m[10])); const far = Math.hypot(x - eye[0], y - eye[1], z - eye[2]); i.gap = far - r; i.away = far + (r > 1.6 ? r : 0);
      for (let a = 0; a < 3; a++) for (const s of [1, -1]) { if (a === 2 && s < 0) continue; const A = P[3] + s * P[a], B = P[7] + s * P[4 + a], C = P[11] + s * P[8 + a], D = P[15] + s * P[12 + a]; if (A * x + B * y + C * z + D < -r * Math.hypot(A, B, C)) return false; } return true;
    }
    const lp = new Float32Array(16), lc = new Float32Array(12);
    // Paints every item into the frame that is open now.
    function things(shown, VP, eye, light, { D, SM }, time, lod = 0, turn = 0, focal = 1e9) {
      gl.clearColor(...light.fogC, 1); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT); let u, was = {}; const v = light.vol, b = light.probe && light.probe.ready ? light.probe : null;
      // Only leaves have holes in them. Everything else uses a shader without holes, so the graphics card can skip what is hidden.
      const use = (q) => { gl.useProgram(q.p); u = q.u; was = {}; gl.uniform1i(u.map, 0); gl.uniform1i(u.NR, 7); if (q.sizes !== sizes) { q.sizes = sizes; gl.uniform1fv(u.SC, SC); gl.uniform1fv(u.ST, ST); gl.uniform1fv(u.RS, RS); } gl.uniformMatrix4fv(u.VP, false, VP); gl.uniformMatrix4fv(u.SM, false, SM); gl.uniform3fv(u.eye, eye); gl.uniform3fv(u.sunD, D); gl.uniform3fv(u.sunC, light.sun); gl.uniform3fv(u.skyT, light.sky); gl.uniform3fv(u.skyB, light.ground); gl.uniform3fv(u.box, light.box); gl.uniform3fv(u.fogC, light.fogC); gl.uniform1f(u.fog, light.fog || 0); gl.uniform1f(u.shade, 1); gl.uniform1f(u.soft, light.soft ?? 0.03); gl.uniform1f(u.time, time); gl.uniform1f(u.lod, lod); gl.uniform1f(u.turn, turn);
      gl.uniform4fv(u.LP, lp); gl.uniform3fv(u.LC, lc);
      bind(8, dim.t, u.sh); bind(9, dim.t, u.SR); put(2, A2, mats[0], u.MT); put(10, A2, mats[1], u.MC); put(3, gl.TEXTURE_CUBE_MAP, b ? b.t : noCube, u.CU); put(4, gl.TEXTURE_3D, v ? v.a : grain, u.G0); put(5, gl.TEXTURE_3D, v ? v.b : grain, u.G1); put(6, gl.TEXTURE_3D, grain, u.NZ);
      gl.uniform4f(u.CP, ...(b ? b.pos : [0, 0, 0]), b ? (b.lo ? 2 : 1) : 0); if (b && b.lo) { gl.uniform3fv(u.CA, b.lo); gl.uniform3fv(u.CB, b.hi); } gl.uniform4f(u.GA, ...(v ? v.lo : [0, 0, 0]), v ? v.cell * 0.75 : 0); gl.uniform3fv(u.GB, v ? v.inv : [1, 1, 1]); gl.uniform1f(u.GM, v ? v.max * (light.bounce ?? 1) : 1); };
      lp.fill(0); lc.fill(0); (light.lamps || []).slice(0, 4).forEach((l, i) => { lp.set([...l.at, l.fall || 2], i * 4); lc.set(l.color, i * 3); }); shown = shown.filter((i) => near(i, VP, eye));
      const whole = [0, 0, 0, 0], clear = (i) => i.glass || (i.alpha ?? 1) < 1 || i.mapKind === 2;
      const white = [1, 1, 1], num = (k, x) => { if (was[k] !== x) gl.uniform1f(u[k], was[k] = x); }, tex = (n, t) => { if (was[n] !== t) { was[n] = t; gl.activeTexture(gl.TEXTURE0 + n); gl.bindTexture(gl.TEXTURE_2D, t); } };
      const one = (i) => {
        const m = i.m || still, c = i.tint || white, g = i.mesh; if (was.m !== m) gl.uniformMatrix4fv(u.M, false, was.m = m); if (was.r !== c[0] || was.g !== c[1] || was.b !== c[2]) gl.uniform3f(u.tint, was.r = c[0], was.g = c[1], was.b = c[2]);
        num("alpha", clear(i) ? i.alpha ?? 1 : i.live ? (g.many && !i.fresh || i.cut ? 0.5 : 0.85) : 1); num("glow", i.mapKind === 5 ? i.matt || 0 : i.glow ?? 1); num("glass", i.glass || 0); num("dry", i.dry || 0); num("bump", i.add && i.map && !i.shine ? 9 : i.bump || 0); num("useMap", i.map ? i.mapKind || 1 : 0);
        if (i.mapKind === 6 || i.mapKind === 4) { gl.uniform4fv(u.part, i.map && i.map.part || whole); gl.uniform4fv(u.deep, i.map && i.map.deep || whole); } tex(7, i.nr ? i.nr.t : i.map && i.map.near ? i.map.near.t : blank); tex(0, i.map ? i.map.t : blank); drawMesh(g.far && g.far.cell * focal < i.gap * 1.15 ? g.far : g);
      };
      gl.enable(gl.DEPTH_TEST); gl.disable(gl.BLEND); const firm = shown.filter((i) => !clear(i)).sort((a, b) => a.away - b.away); use(solid); firm.filter((i) => !i.cut).forEach(one); const leaves = firm.filter((i) => i.cut); if (leaves.length) { use(leafy); leaves.forEach(one); use(solid); }
      gl.enable(gl.BLEND); gl.blendColor(0, 0, 0, 0.85); gl.depthMask(false); for (const i of shown.filter(clear)) { gl.blendFuncSeparate(i.glass ? gl.ONE : gl.SRC_ALPHA, i.add ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, !i.live ? gl.ONE : i.glass ? gl.CONSTANT_ALPHA : gl.ZERO); gl.depthMask(!!i.solid); one(i); } gl.depthMask(true); gl.disable(gl.BLEND);
    }
    /* A picture of the surroundings in all six directions, for reflections. lo and hi: the walls of the room, so reflections line up with it. */
    function probe(pos, lo, hi) {
      const n = phone ? 128 : 256, C = gl.TEXTURE_CUBE_MAP, t = gl.createTexture(), z = gl.createRenderbuffer(), f = gl.createFramebuffer(), P = lens(Math.PI / 2, 1, 0.05, 80, 0, 0), way = [[[1, 0, 0], [0, -1, 0]], [[-1, 0, 0], [0, -1, 0]], [[0, 1, 0], [0, 0, 1]], [[0, -1, 0], [0, 0, -1]], [[0, 0, 1], [0, -1, 0]], [[0, 0, -1], [0, -1, 0]]]; let face = 0;
      gl.bindTexture(C, t); gl.texStorage2D(C, Math.log2(n) + 1, hdr ? gl.RGBA16F : gl.RGBA8, n, n); gl.texParameteri(C, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); gl.texParameteri(C, gl.TEXTURE_MAG_FILTER, gl.LINEAR); gl.bindRenderbuffer(gl.RENDERBUFFER, z); gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, n, n);
      return { t, pos, lo, hi, ready: false, step(items, light, faces = 1) { const shown = items.filter((i) => !i.hide && !i.noprobe), S = sunView(light); shadows(shown, light, S.SM); pictures(shown, still, pos); for (let q = 0; q < faces; q++) { gl.bindFramebuffer(gl.FRAMEBUFFER, f); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_CUBE_MAP_POSITIVE_X + face, t, 0); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, z); gl.viewport(0, 0, n, n); things(shown, mul(P, look(pos, V.add(pos, way[face][0]), way[face][1])), pos, { ...light, probe: null }, S, 0); face = (face + 1) % 6; } if (faces > 5 || !face) this.ready = true; gl.bindTexture(C, t); gl.generateMipmap(C); } };
    }
    // Bounced light from a file made by scripts/bake.mjs. Two of them can be mixed, for day and night.
    function volume(A, B = A) {
      const [x, y, z] = A.n, n = x * y * z, raw = [A, B].map((v) => { let d = bytes(v.d); // Each point is evened out with its neighbours, or walls show faint stripes.
        for (const [st, len] of [[1, x], [x, y], [x * y, z]]) { const o = new Float32Array(n * 6); for (let i = 0; i < n; i++) { const p = Math.floor(i / st) % len, l = p ? i - st : i, r = p < len - 1 ? i + st : i; for (let c = 0; c < 6; c++) o[i * 6 + c] = (d[l * 6 + c] + 2 * d[i * 6 + c] + d[r * 6 + c]) / 4; } d = o; } return d; }), buf = [new Uint8Array(n * 4), new Uint8Array(n * 4)], tex = buf.map(() => { const t = gl.createTexture(), K = gl.TEXTURE_3D; gl.bindTexture(K, t); gl.texStorage3D(K, 1, gl.RGBA8, x, y, z); for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE]]) gl.texParameteri(K, k, v); return t; });
      const one = { a: tex[0], b: tex[1], lo: A.lo, cell: A.s, inv: A.n.map((q) => 1 / (q * A.s)), max: Math.max(A.max, B.max), blend(t) { const p = Math.sqrt(A.max / one.max) * (1 - t), q = Math.sqrt(B.max / one.max) * t; for (let i = 0, j = 0, k = 0; i < n; i++, j += 6, k += 4) for (let c = 0; c < 3; c++) { buf[0][k + c] = raw[0][j + c] * p + raw[1][j + c] * q; buf[1][k + c] = raw[0][j + 3 + c] * (1 - t) + raw[1][j + 3 + c] * t; } tex.forEach((h, i) => { gl.bindTexture(gl.TEXTURE_3D, h); gl.texSubImage3D(gl.TEXTURE_3D, 0, 0, 0, 0, x, y, z, gl.RGBA, gl.UNSIGNED_BYTE, buf[i]); }); return one; } }; return one.blend(0);
    }
    // A sky to put on a large box around the scene: { mapKind: 4, map: world.sky({...}) }.
    function sky(q) {
      const w = phone ? 1024 : 2048, t = texture(w, w / 2, ...(hdr ? [gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT] : [gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE])), f = frame([gl.COLOR_ATTACHMENT0, t]), p = program(PV, SK), L = (c) => (typeof c === "string" ? lin(c) : c); gl.viewport(0, 0, w, w / 2); gl.disable(gl.DEPTH_TEST); gl.disable(gl.BLEND); gl.useProgram(p.p); gl.bindVertexArray(none); for (const k of ["zen", "hor", "low", "hot", "lit", "dim"]) gl.uniform3fv(p.u[k], V.mul(L(q[k]), q[k + "X"] ?? 1)); gl.uniform3fv(p.u.sun, V.norm(q.sun)); gl.uniform1f(p.u.cover, q.cover ?? 0.5); gl.uniform1f(p.u.stars, q.stars || 0); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.deleteFramebuffer(f); gl.deleteProgram(p.p); return { t };
    }
    /* Draws one scene. items: { mesh, m, tint, alpha, glow, bump, map, mapKind, cast, hide, glass }. detail: share of full sharpness. */
    function draw(items, cam, light, { alpha = 1, first = true, time = 0, detail = 1, key = 0, rest = false } = {}) {
      size(); const mem = slot(key), share = clamp(scale * detail, 0.25, 1), w = clamp(Math.round(cw * share / 28) * 28, 28, W), h = clamp(Math.round(ch * share / 28) * 28, 28, H), kx = w / W, ky = h / H, aspect = cw / ch, near = cam.near || 0.05, far = cam.far || 60, sx = cam.sx || 0, sy = cam.sy || 0, view = look(cam.eye, cam.to, cam.up), VP = mul(lens(cam.fov, aspect, near, far, sx, sy), view), S = sunView(light);
      const pass = (f, s, p) => { gl.bindFramebuffer(gl.FRAMEBUFFER, f); if (f) gl.clear(gl.COLOR_BUFFER_BIT); s ? gl.viewport(0, 0, w / s, h / s) : gl.viewport(0, 0, cw, ch); gl.useProgram(p.p); gl.uniform2f(p.u.k, kx, ky); gl.uniform2f(p.u.F, W, H); gl.uniform1f(p.u.turn, turn); return p.u; }, tri = () => gl.drawArrays(gl.TRIANGLES, 0, 3); let turn = 0;
      // The finished picture goes on the screen.
      const show = (warp) => {
        gl.disable(gl.DEPTH_TEST); gl.bindVertexArray(none); const x = pass(null, 0, fx), [b1, b2] = mem.id ? [5, 6] : [2, 4]; if (!first) { gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); } bind(0, mem.pair[1].t, x.D); bind(1, T.b[b1].t, x.B); bind(2, T.b[b2].t, x.B2); gl.uniform4f(x.warp, ...warp); gl.uniform2f(x.k, ...mem.k); gl.uniform2f(x.G, cw, ch); gl.uniform3fv(x.cool, light.cool || [1, 1, 1]); gl.uniform3fv(x.warm, light.warm || [1, 1, 1]);
        gl.uniform1f(x.bloom, light.bloom ?? 0.5); gl.uniform1f(x.expo, light.expo ?? 1); gl.uniform1f(x.alpha, first ? 1 : alpha); gl.uniform1f(x.time, time % 10); gl.uniform1f(x.vig, light.vig ?? 0.7); tri(); gl.disable(gl.BLEND); gl.activeTexture(gl.TEXTURE0);
      }, seen = (P, p) => { const w = P[3] * p[0] + P[7] * p[1] + P[11] * p[2] + P[15]; return [(P[0] * p[0] + P[4] * p[1] + P[8] * p[2] + P[12]) / w * 0.5 + 0.5, (P[1] * p[0] + P[5] * p[1] + P[9] * p[2] + P[13]) / w * 0.5 + 0.5, w]; };
      // While one scene fades into the next, they take turns: one is drawn, the other shows its last picture, grown by as much as the camera came closer.
      if (rest && mem.VP && mem.T === T && count - mem.last < 4) { const [x0, y0, w0] = seen(mem.VP, cam.to), [x1, y1, w1] = seen(VP, cam.to), z = w1 / w0 * mem.zoom * Math.tan(cam.fov / 2); show([z, z, x0 - x1 * z, y0 - y1 * z]); return null; }
      mem.T = T; mem.last = count; mem.k = [kx, ky]; mem.zoom = 1 / Math.tan(cam.fov / 2);
      const J = W3.steady === false ? [0, 0] : nudge[mem.n = (mem.n + 1) % 32], P = lens(cam.fov, aspect, near, far, sx + 2 * J[0] / w, sy + 2 * J[1] / h), shown = items.filter((i) => !i.hide); turn = W3.steady === false ? 0 : mem.n * 5.588238; for (const i of shown) { const v = sum(i), n = i.mesh.stamp || 0; i.live = i.sum !== v; i.calm = i.live && i.sum !== undefined ? 0 : (i.calm ?? 99) + 1; i.sum = v; i.was = i.live ? i.now : null; if (i.live) i.now = Float32Array.from(i.m || still); i.fresh = i.mesh.many && n - i.drawn === 1 ? 1 : 0; i.drawn = n; }
      shadows(shown, light, S.SM, mem.dark); pictures(shown, VP, cam.eye); gl.bindFramebuffer(gl.FRAMEBUFFER, T.rs); gl.viewport(0, 0, w, h); things(shown, mul(P, view), cam.eye, light, S, time, clamp(Math.log2(w / cw) - 0.4, -1.8, 0), turn, h / 2 / Math.tan(cam.fov / 2));
      gl.disable(gl.DEPTH_TEST); gl.bindVertexArray(none); const useAO = ao && !phone && (light.ao ?? 1) > 0, zq = [(far + near) / (near - far), 2 * far * near / (near - far)];
      if (useAO) {
        let a = pass(T.ao, 2, aoP); bind(0, T.dep, a.D); gl.uniform4f(a.Q, P[0], P[5], ...zq); gl.uniform2f(a.S, w, h); gl.uniform1f(a.R, light.aoR || 0.22); tri();
        a = pass(T.ao2, 2, calm); bind(0, T.at2, a.D); tri(); }
      if (cam.lens) {
        if (!T.df) T.df = [0, 1].map(() => { const t = texture(W / 2, H / 2, ...T.cf), f = frame([gl.COLOR_ATTACHMENT0, t]); T.t.push(t); T.f.push(f); return { t, f }; });
        let l = pass(T.df[0].f, 2, lensP); bind(0, T.col, l.D); bind(1, T.dep, l.Z); gl.uniform2f(l.S, w / 2, h / 2); gl.uniform2f(l.Q, ...zq); gl.uniform1f(l.focus, cam.focus || 1); gl.uniform1f(l.lens, cam.lens); tri();
        l = pass(T.df[1].f, 2, calm); bind(0, T.df[0].t, l.D); tri(); }
      if (light.mist) {
        if (!T.v) T.v = [0, 1].map(() => { const t = texture(W / 4, H / 4, ...T.cf), f = frame([gl.COLOR_ATTACHMENT0, t]); T.t.push(t); T.f.push(f); return { t, f }; });
        let l = pass(T.v[0].f, 4, shaft); bind(0, T.dep, l.Z); bind(8, dim.t, l.sh); gl.uniformMatrix4fv(l.IV, false, undo(VP)); gl.uniformMatrix4fv(l.SM, false, S.SM); gl.uniform3fv(l.eye, cam.eye); gl.uniform1f(l.reach, light.reach || 8); tri();
        for (const i of [0, 1]) { l = pass(T.v[1 - i].f, 4, blur); bind(0, T.v[i].t, l.D); gl.uniform2f(l.S, i ? 0 : 3.2 / w, i ? 3.2 / h : 0); gl.uniform1f(l.n, 4); gl.uniform1f(l.cut, 0); tri(); } }
      // This frame joins the earlier ones. A change of light in the whole room counts as movement.
      const lit = V.len(light.sun) + V.len(light.sky) * 3 + (light.lamps || []).reduce((n, l) => n + V.len(l.color), 0), steady = Math.abs(lit - (mem.lit ?? lit)) < 0.004 * lit; mem.lit = lit; mem.rest = steady ? Math.min(1, (mem.rest ?? 0) + 0.1) : 0;
      let l = pass(T.pre.f, 1, ready); bind(0, T.col, l.D); bind(1, T.dep, l.Z); bind(2, T.at3, l.A); bind(3, cam.lens ? T.df[1].t : blank, l.DF); bind(4, light.mist ? T.v[0].t : blank, l.VO); gl.uniform2f(l.S, w, h); gl.uniform2f(l.J, ...J); gl.uniform2f(l.Q, ...zq); gl.uniform3fv(l.mist, V.mul(light.sun, light.mist || 0)); gl.uniform1f(l.ao, useAO ? light.ao ?? 1 : 0); gl.uniform1f(l.focus, cam.focus || 1); gl.uniform1f(l.lens, cam.lens || 0);
      gl.uniformMatrix4fv(l.RP, false, mem.VP && VP.some((v, i) => v !== mem.VP[i]) ? times(mem.VP, undo(VP)) : same); tri();
      const movers = mem.VP ? shown.filter((i) => i.was && !i.cut && (i.glass || (i.alpha ?? 1) >= 1 && i.mapKind !== 2) && (i.fresh || i.was.some((v, j) => v !== i.now[j]))).sort((a, b) => !!a.glass - !!b.glass) : [];
      if (movers.length) {
        if (!T.mv) T.f.push(T.mv = frame([gl.COLOR_ATTACHMENT0, T.pre.p[3]], [gl.DEPTH_ATTACHMENT, T.dep])); gl.bindFramebuffer(gl.FRAMEBUFFER, T.mv); gl.viewport(0, 0, w, h); gl.useProgram(trail.p); const m = trail.u; gl.uniformMatrix4fv(m.VP, false, mul(P, view)); gl.uniformMatrix4fv(m.CP, false, VP); gl.uniformMatrix4fv(m.OP, false, mem.VP);
        gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.depthMask(false); gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(-1, -2); for (const i of movers) { gl.uniformMatrix4fv(m.M, false, i.now); gl.uniformMatrix4fv(m.OM, false, i.was); gl.uniform1f(m.many, i.fresh); drawMesh(i.mesh); }
        gl.disable(gl.POLYGON_OFFSET_FILL); gl.depthMask(true); gl.depthFunc(gl.LESS); gl.disable(gl.DEPTH_TEST); gl.bindVertexArray(none); }
      const [now, old] = mem.pair; mem.pair = [old, now]; l = pass(now.f, 0, add); T.pre.p.forEach((t, i) => bind(i, t, [l.D, l.L, l.HI, l.MO][i])); bind(4, old.t, l.P); gl.uniform2f(l.S, w, h); gl.uniform2f(l.J, ...J); gl.uniform2f(l.G, cw, ch); gl.uniform1f(l.rest, mem.rest); gl.uniform1f(l.keep, mem.VP && W3.steady !== false ? 1 : 0); mem.VP = VP; tri();
      let from = now.t, size0 = 1; (mem.id ? [0, 1, 5, 3, 6] : [0, 1, 2, 3, 4]).map((i) => T.b[i]).forEach((b, i) => { const l = pass(b.f, b.s, blur); bind(0, from, l.D); if (!i) gl.uniform2f(l.F, w, h); gl.uniform2f(l.S, i % 2 ? 1.2 * b.s / w : 0, i % 2 ? 0 : 1.2 * b.s / h); gl.uniform1f(l.n, size0); gl.uniform1f(l.cut, i ? 0 : light.cut || 1.1); tri(); from = b.t; size0 = b.s; });
      show([1, 1, 0, 0]);
      // Where a place in the scene is on the screen, in CSS pixels.
      return { VP, spot(p) { const X = VP[0] * p[0] + VP[4] * p[1] + VP[8] * p[2] + VP[12], Y = VP[1] * p[0] + VP[5] * p[1] + VP[9] * p[2] + VP[13], w = VP[3] * p[0] + VP[7] * p[1] + VP[11] * p[2] + VP[15]; return { x: (X / w * 0.5 + 0.5) * canvas.clientWidth, y: (0.5 - Y / w * 0.5) * canvas.clientHeight, front: w > 0 }; } };
    }
    // Slow computers get fewer pixels, not fewer frames. How many is measured at the start, behind the curtain, so that nobody has to find out by being late.
    let scale = 0.66, roof = 1, fixed = false, hz = 16.7, beat = 16.7, half = false, wait = 1200, spare = 0, patience = 2500, raised = 0, past = 0, turned = 0, first = null, list = [];
    { const a = []; let l = 0; const look = (t) => { if (l) a.push(t - l); l = t; if (a.length > 6) hz = clamp([...a].sort((x, y) => x - y)[a.length >> 2], 4, 16.7); if (a.length < 40) requestAnimationFrame(look); }; requestAnimationFrame(look); } // How often this screen shows a new picture.
    const spy = { t: texture(2, 2, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE), px: new Uint8Array(4) }; spy.f = frame([gl.COLOR_ATTACHMENT0, spy.t]);
    // one: draws the view once. Says how sharp it can be when a frame may take that share of its time.
    let base = 0;
    function tune(one, share = 0.71) {
      if (fixed) return scale; const now = () => performance.now(), done = () => { gl.bindFramebuffer(gl.FRAMEBUFFER, spy.f); gl.clear(gl.COLOR_BUFFER_BIT); gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, spy.px); }, keep = scale;
      const run = (s, n) => { scale = s; one(); done(); const t = now(); for (let i = 0; i < n; i++) one(); done(); return (now() - t) / n; };
      run(0.45, 0); let A, B; const known = base; if (base) { const t = run(0.7, 2); A = Math.min(base, t * 0.6); B = (t - A) / 0.49; } else { const start = now(); let a = run(0.45, 2), b; while (a < 20 && now() - start < 75) a = Math.min(a, run(0.45, 2)); b = a > 40 ? a * 2.4 : run(0.85, 2); if (a <= 40) b = Math.min(b, run(0.85, 3)); B = Math.max(0.5, (b - a) / 0.52); base = A = Math.max(0, a - B * 0.2025); } world.measured = [A, B, now()].map((x) => Math.round(x * 10) / 10); const near = (v) => clamp(Math.sqrt(Math.max(0, v)), 0.45, 1), fit = (ms) => { const s = near((ms * share * (known ? 0.86 : 1) - A) / B); return known ? s : near(s * s + (ms * share - run(s, 4)) / B); }; // A first guess, and one step to put it right.
      // A fast screen on a computer that cannot fill it: an even 60 looks smoother than an uneven 90.
      const quick = hz < 11 ? fit(hz) : 0; half ||= hz < 11 && quick < 0.6; beat = half ? hz * Math.round(16.7 / hz) : hz; scale = keep; return half || !quick ? fit(beat) : quick;
    }
    const aim = (v) => { if (!fixed) { scale = roof = v; wait = 600; list = []; } };
    // True when this turn of the screen should pass without a new picture.
    function skip(now) { if (!half) return false; if (now - turned < beat - hz * 0.5) return true; turned = now; return false; }
    // Every 24 frames it looks at how long they took. Late? Fewer pixels at once. On time for a while? Back up in small steps, never above what was measured.
    function pace(now) {
      const d = now - past; past = now; if (d > 250 || d <= 0 || fixed) return; if (wait > 0) { wait -= d; return; } if (list.push(d) < (list.length === 6 && list.every((x) => x > beat * 1.7) ? 6 : 24)) return;
      const all = list.reduce((a, b) => a + b), n = Math.round(list.length * 0.875), t = list.sort((a, b) => a - b).slice(0, n).reduce((a, b) => a + b) / n; list = []; if (t < beat * 0.8) beat = Math.max(hz, half ? 16 : 0);
      if (t > beat * 1.1) {
        if (!half && hz < 11 && scale < 0.56) { half = true; beat = hz * Math.round(16.7 / hz); scale = roof = Math.min(1, roof * 1.35); first = null; wait = 600; return; } // Still late with few pixels: every second turn, and sharper.
        spare = 0; wait = 250; first ||= { t, scale }; if (now - raised < 4000) { roof = Math.min(roof, scale * 0.97); patience = Math.min(60000, patience * 2); }
        if ((scale / first.scale) ** 2 < 0.35 || scale <= 0.36) { beat = t; if (t > first.t * 0.92) scale = first.scale; first = null; } // No faster with fewer pixels? Then the browser itself is holding back, to save battery for example: this is the new beat, and the pixels come back.
        else scale = Math.max(0.36, scale * (t > beat * 1.6 ? 0.75 : t > beat * 1.3 ? 0.86 : 0.93));
      } else { first = null; spare += all; if (spare > patience && scale < roof) { scale = Math.min(roof, scale * 1.05); raised = now; spare = patience - 700; wait = 150; } }
    }
    // The line from the eye through a point on the screen.
    function ray(cam, px, py) { const w = canvas.clientWidth, h = canvas.clientHeight, z = V.norm(V.sub(cam.to, cam.eye)), x = V.norm(V.cross(z, [0, 1, 0])), y = V.cross(x, z), t = Math.tan(cam.fov / 2); return V.norm(V.add(z, V.add(V.mul(x, ((px / w * 2 - 1) - (cam.sx || 0)) * t * w / h), V.mul(y, ((1 - py / h * 2) - (cam.sy || 0)) * t)))); }
    const world = { gl, mesh, picture, surfaces, model, photoSky, probe, volume, sky, draw, pace, tune, aim, skip, ray, phone, get scale() { return scale; }, fix(v) { scale = roof = v; fixed = true; } }; return world;
  }
  const hit = (o, d, lo, hi) => { let a = 0, b = 1e9; for (let i = 0; i < 3; i++) { const p = (lo[i] - o[i]) / d[i], q = (hi[i] - o[i]) / d[i]; a = Math.max(a, Math.min(p, q)); b = Math.min(b, Math.max(p, q)); } return a <= b ? a : null; };
  // Gives a list of materials its kind of surface: made(M, { wood: ["oak"] }).
  const made = (M, kinds) => { for (const [k, names] of Object.entries(kinds)) for (const n of names) M[n].k[1] += 10 * KIND[k]; return M; };
  // For scripts/bake.mjs: every triangle in the room, with its colour and how much it glows.
  const dump = (items) => { const out = []; for (const i of items) { if (i.hide || i.glass || i.add || (i.alpha ?? 1) < 0.6 || [2, 4, 6].includes(i.mapKind) || !i.mesh.shape) continue; const { v, i: x } = i.mesh.shape, M = i.m || at(), c = i.mesh.copies, n = c ? i.mesh.count : 1, tint = i.mean || i.tint || [1, 1, 1], lit = i.map && (i.mapKind || 1) === 1; for (let q = 0; q < n; q++) for (let t = 0; t < x.length; t += 3) { for (let a = 0; a < 3; a++) { const o = x[t + a] * 14, z = c ? c[q * 8 + 3] : 1; out.push(...point(M, [0, 1, 2].map((b) => v[o + b] * z + (c ? c[q * 8 + b] : 0)))); } const o = x[t] * 14, col = [0, 1, 2].map((a) => Math.min(0.85, v[o + 6 + a] * tint[a] * (c ? c[q * 8 + 4 + a] : 1) * (lit ? 0.05 : 1))), g = lit ? 0 : v[o + 11] * (i.glow ?? 1) * (c ? c[q * 8 + 7] : 1); out.push(...col, ...col.map((y) => y * g)); } } return new Float32Array(out); };
  return { made, dump, bytes, V, at, mul, point, mat, lin, Shape, curve, make, hit, clamp, mix, smooth, keep: false };
})();
