// The game's shaders, which are those in Sources/ExplodingFistApp/Shaders.swift put into WebGL's language, under the same names. A change
// there must be made here too. BBCGameKit's Web/painted/metal.js says how they are given their numbers.

export const common = `
precision highp sampler2D;
// WebGL doesn't say what smoothstep does with its edges the wrong way round. Metal does, and the game uses it.
float mstep(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0., 1.); return t * t * (3. - 2. * t); }
`;

export const vertex = {
  fullscreenVertex: { code: `
out vec2 uv;
void main() {
  vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
  gl_Position = vec4(p * 2. - 1., 0, 1);
  uv = vec2(p.x, 1. - p.y);
}` },
  spriteVertex: { stride: 64, instanced: true, fields: [[4, 'FLOAT', 0], [4, 'FLOAT', 16], [4, 'FLOAT', 32], [4, 'FLOAT', 48]], code: `
layout(location = 0) in vec4 posSize; layout(location = 1) in vec4 from; layout(location = 2) in vec4 tint; layout(location = 3) in vec4 extra;
layout(std140) uniform B1 { vec4 xform; };
out vec2 uv, local; out vec4 colour; out float kind;
const vec2 Q[6] = vec2[6](vec2(-.5, -.5), vec2(.5, -.5), vec2(-.5, .5), vec2(.5, -.5), vec2(.5, .5), vec2(-.5, .5));
const vec2 TQ[6] = vec2[6](vec2(0, 1), vec2(1, 1), vec2(0, 0), vec2(1, 1), vec2(1, 0), vec2(0, 0));
void main() {
  float ca = cos(extra.x), sa = sin(extra.x);
  vec2 p = Q[gl_VertexID] * posSize.zw, r = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca) + posSize.xy;
  gl_Position = vec4((r - xform.xy) * xform.zw, 0, 1);
  uv = mix(from.xy, from.zw, TQ[gl_VertexID]);
  local = Q[gl_VertexID] * 2.;
  colour = tint;
  kind = extra.y;
}` },
};

export const fragment = {
  classicBlitFragment: `
uniform sampler2D T0; in vec2 uv; out vec4 result;
void main() { result = vec4(texture(T0, uv).rgb, 1); }`,

  hiresBackdropFragment: `
uniform sampler2D T0; in vec2 uv; out vec4 result;
layout(std140) uniform B0 { float time, fx; int stage; float shakeX, shakeY; };
void main() {
  vec2 at = uv + vec2(shakeX / 1024., shakeY / 768.);
  // The koi pond ripples
  if (fx > .5 && stage == 1 && at.x > .50 && at.x < .91 && at.y > .54 && at.y < .64) at.x += sin(at.y * 190. - time * 2.4 + at.x * 16.) * .00085;
  at = clamp(at, vec2(.001), vec2(.999));
  vec3 c = texture(T0, at).rgb;
  if (fx > .5) {
    if (stage == 2) {
      // The dojo's lantern, and the sun through its door
      float r = length((at - vec2(.50, .345)) * vec2(1, .78));
      c += vec3(1, .62, .18) * (exp(-r * r * 72.) * .16 * (.85 + .15 * sin(time * 2.1)));
      float across = (at.x - .86) * .95 + (at.y - .36) * .55;
      float beam = smoothstep(-.22, -.02, across) * (1. - smoothstep(.02, .24, across));
      float door = smoothstep(.45, .85, at.x) * smoothstep(.28, .42, at.y) * (1. - smoothstep(.75, .95, at.y));
      c += vec3(1, .88, .62) * beam * door * .08;
    } else if (stage == 1) {
      // Sun on the pond
      vec2 pond = (at - vec2(.70, .59)) * vec2(2.6, 8);
      float shimmer = max(0., sin(at.x * 95. + time * 1.9) * cos(at.y * 140. - time * 1.4));
      c += vec3(.95, .98, 1) * pow(shimmer, 6.) * mstep(1., .2, length(pond)) * .18;
    }
  }
  result = vec4(c, 1);
}`,

  spriteFragment: `
uniform sampler2D T0; in vec2 uv, local; in vec4 colour; in float kind; out vec4 result;
void main() {
  float a, r = length(local);
  if (kind > .5 && kind < 1.5) { r = dot(local, local); a = exp(-r * 2.6) * mstep(1., .25, r); }        // a soft shadow
  else if (kind >= 1.5 && kind < 2.5) a = mstep(1., .15, r);                                            // a petal or a mote of dust
  else if (kind >= 2.5) { float d = (r - .72) * 5.5; a = exp(-d * d) * (1. - smoothstep(.88, 1., r)); } // a ring, where a blow lands
  else { result = texture(T0, uv) * colour; return; }
  a *= colour.a;
  result = vec4(colour.rgb * a, a);
}`,
};
