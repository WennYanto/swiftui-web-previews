// Draws 3D scenes with WebGL. Sources/RealityKit/Scene.swift describes the numbers that Swift sends.

type Numbers = Float32Array | number[];
/** Red, green and blue, for a surface that looks up, sideways or down. */
type SkyLight = Record<"above" | "around" | "below", number[]>;
type Places = Record<string, WebGLUniformLocation | null>;
interface Mesh { shape: WebGLVertexArrayObject; count: number }
interface Model {
  mesh: Mesh | undefined; image: number; color: number[]; isLit: number; isRepeating: number; isSkyLit: number; matrix: number[];
}

const SHADOW_SIZE = 2048;
const decoder = new TextDecoder();

const VERTEX = `#version 300 es
layout(location = 0) in vec3 corner;
layout(location = 1) in vec3 direction;
layout(location = 2) in vec2 spot;
uniform mat4 view, model, sunView;
out vec3 normal, shadowPlace;
out vec2 imagePlace;
out float distanceToEye;
void main() {
  vec4 place = model * vec4(corner, 1.0);
  normal = mat3(model) * direction;
  imagePlace = spot;
  shadowPlace = (sunView * place).xyz * 0.5 + 0.5;
  gl_Position = view * place;
  distanceToEye = gl_Position.w;
}`;

const FRAGMENT = `#version 300 es
precision highp float;
precision highp sampler2DShadow;
in vec3 normal, shadowPlace;
in vec2 imagePlace;
in float distanceToEye;
uniform vec4 color;
uniform bool isLit, hasImage;
uniform sampler2D image;
uniform sampler2DShadow shadows;
uniform float shadowDistance;
uniform vec3 toSun, sunLight, skyAbove, skyAround, skyBelow;
out vec4 result;

const float GLARE = 0.025; // the sun that even a dull surface reflects, whatever its color

vec3 toLinear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 toScreen(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

/** Keeps bright colors from turning white at once: straight at first, then a soft shoulder. */
vec3 toneMap(vec3 c) {
  const float START = 0.76;
  vec3 over = max(c - START, 0.0);
  return min(c, START) + (1.0 - START) * over / (over + 1.0 - START);
}

float sunShare(vec3 n) {
  if (shadowDistance <= 0.0 || distanceToEye > shadowDistance) return 1.0;
  float bias = 0.0006 + 0.0012 * (1.0 - max(dot(n, toSun), 0.0)), sum = 0.0;
  for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++)
    sum += texture(shadows, vec3(shadowPlace.xy + vec2(x, y) / ${SHADOW_SIZE}.0, shadowPlace.z - bias));
  return mix(sum / 9.0, 1.0, smoothstep(0.85, 1.0, distanceToEye / shadowDistance));
}

void main() {
  vec4 paint = color;
  if (hasImage) paint *= texture(image, imagePlace);
  if (!isLit) { result = vec4(paint.rgb * paint.a, paint.a); return; }
  vec3 n = normalize(normal);
  vec3 sky = n.y > 0.0 ? mix(skyAround, skyAbove, n.y) : mix(skyAround, skyBelow, -n.y);
  float facing = max(dot(n, toSun), 0.0);
  vec3 sun = facing > 0.0 ? sunLight * facing * sunShare(n) : vec3(0.0);
  result = vec4(toScreen(toneMap(toLinear(paint.rgb) * (sky + sun) + GLARE * sun)) * paint.a, paint.a);
}`;

const SHADOW_VERTEX = `#version 300 es
layout(location = 0) in vec3 corner;
uniform mat4 model, sunView;
void main() { gl_Position = sunView * model * vec4(corner, 1.0); }`;
const SHADOW_FRAGMENT = "#version 300 es\nprecision mediump float;\nvoid main() {}";

// MARK: - Small matrix math. Matrices are lists of 16 numbers, column by column, as WebGL wants them.

function multiply(a: Numbers, b: Numbers) {
  const result = new Float32Array(16);
  for (let column = 0; column < 4; column++) for (let row = 0; row < 4; row++) {
    for (let i = 0; i < 4; i++) result[column * 4 + row] += a[i * 4 + row] * b[column * 4 + i];
  }
  return result;
}
const dot = (a: Numbers, b: Numbers) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a: Numbers, b: Numbers) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const normalize = (a: number[]) => a.map((part) => part / Math.hypot(...a));

/** From the world to what someone sees who stands at `place` and has these directions. */
const viewFrom = (x: Numbers, y: Numbers, z: Numbers, place: Numbers) => [
  x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, -dot(x, place), -dot(y, place), -dot(z, place), 1,
];

function perspective(degrees: number, aspect: number, near: number, far: number) {
  const f = 1 / Math.tan((degrees * Math.PI) / 360);
  return [f / aspect, 0, 0, 0, 0, f, 0, 0, 0, 0, (far + near) / (near - far), -1, 0, 0, (2 * far * near) / (near - far), 0];
}

// MARK: - The renderer

export class Renderer {
  #gl: WebGL2RenderingContext;
  #canvas: HTMLCanvasElement;
  #program: { program: WebGLProgram; places: Places };
  #shadowProgram: { program: WebGLProgram; places: Places };
  #shadowMap: WebGLTexture;
  #shadowBuffer: WebGLFramebuffer;
  #meshes = new Map<number, Mesh>();
  #images = new Map<number, WebGLTexture>();
  #skies = new Map<number, SkyLight>();

  constructor() {
    this.#canvas = document.createElement("canvas");
    const gl = this.#canvas.getContext("webgl2", { antialias: true, alpha: false, powerPreference: "high-performance" });
    if (!gl) throw new Error("This browser can't draw 3D scenes: it has no WebGL 2.");
    this.#gl = gl;
    this.#program = this.#compile(VERTEX, FRAGMENT);
    this.#shadowProgram = this.#compile(SHADOW_VERTEX, SHADOW_FRAGMENT);

    this.#shadowMap = gl.createTexture();
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.#shadowMap);
    gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, SHADOW_SIZE, SHADOW_SIZE);
    for (const [name, value] of [[gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_MIN_FILTER, gl.LINEAR],
      [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]] as const) {
      gl.texParameteri(gl.TEXTURE_2D, name, value);
    }
    this.#shadowBuffer = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.#shadowBuffer);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, this.#shadowMap, 0);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.activeTexture(gl.TEXTURE0);
    gl.enable(gl.DEPTH_TEST);
    gl.enable(gl.CULL_FACE);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }

  #compile(vertex: string, fragment: string) {
    const gl = this.#gl;
    const program = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]] as const) {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(`3D drawing failed to start: ${gl.getProgramInfoLog(program)}`);
    const places: Places = {};
    for (let i = 0; i < gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS); i++) {
      const { name } = gl.getActiveUniform(program, i)!;
      places[name] = gl.getUniformLocation(program, name);
    }
    return { program, places };
  }

  addMesh(id: number, corners: Float32Array<ArrayBuffer>, triangles: Uint32Array<ArrayBuffer>) {
    const gl = this.#gl;
    const shape = gl.createVertexArray();
    gl.bindVertexArray(shape);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, corners, gl.STATIC_DRAW);
    [3, 3, 2].forEach((size, index) => {
      gl.enableVertexAttribArray(index);
      gl.vertexAttribPointer(index, size, gl.FLOAT, false, 32, [0, 12, 24][index]);
    });
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, triangles, gl.STATIC_DRAW);
    gl.bindVertexArray(null);
    this.#meshes.set(id, { shape, count: triangles.length });
  }

  addImage(id: number, drawing: string) {
    const gl = this.#gl;
    const picture = paint(drawing);
    const texture = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, picture);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    const sharp = gl.getExtension("EXT_texture_filter_anisotropic");
    if (sharp) gl.texParameterf(gl.TEXTURE_2D, sharp.TEXTURE_MAX_ANISOTROPY_EXT, 8);
    this.#images.set(id, texture);
    this.#skies.set(id, measureSky(picture));
  }

  /** Draws one scene and copies it to `target`, a canvas on the page. */
  draw(target: HTMLCanvasElement, numbers: Float32Array<ArrayBuffer>) {
    const gl = this.#gl;
    const ratio = Math.min(devicePixelRatio || 1, 2);
    const width = Math.max(1, Math.round(target.clientWidth * ratio)), height = Math.max(1, Math.round(target.clientHeight * ratio));
    if (target.width !== width || target.height !== height) Object.assign(target, { width, height });
    if (this.#canvas.width < width || this.#canvas.height < height) {
      this.#canvas.width = Math.max(this.#canvas.width, width);
      this.#canvas.height = Math.max(this.#canvas.height, height);
    }

    let at = 0;
    const take = (count: number) => numbers.subarray(at, (at += count));
    const [x, y, z, eye] = [take(3), take(3), take(3), take(3)];
    const [degrees, near, far] = take(3);
    const toSun = take(3), sunColor = take(3);
    const [lux, shadowDistance, skyImage, skyStrength] = take(4);
    const models: Model[] = [];
    while (at < numbers.length) {
      const [mesh, image, red, green, blue, alpha, flags] = take(7), m = take(12);
      models.push({
        mesh: this.#meshes.get(mesh), image, color: [red, green, blue, alpha], isLit: flags & 1, isRepeating: flags & 2, isSkyLit: flags & 4,
        matrix: [m[0], m[1], m[2], 0, m[3], m[4], m[5], 0, m[6], m[7], m[8], 0, m[9], m[10], m[11], 1],
      });
    }

    const sunView = shadowDistance > 0 ? this.#drawShadows(models, toSun, eye, z, shadowDistance) : new Float32Array(16);
    const { program, places } = this.#program;
    gl.useProgram(program);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, width, height);
    gl.clearColor(0, 0, 0, 1);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.uniformMatrix4fv(places.view, false, multiply(perspective(degrees, width / height, near, far), viewFrom(x, y, z, eye)));
    gl.uniformMatrix4fv(places.sunView, false, sunView);
    gl.uniform1i(places.image, 0);
    gl.uniform1i(places.shadows, 1);
    gl.uniform1f(places.shadowDistance, shadowDistance);
    gl.uniform3fv(places.toSun, toSun);
    gl.uniform3fv(places.sunLight, [...sunColor].map((part) => toLinear(part) * lux * SUN));
    const sky = this.#skies.get(skyImage) ?? { above: [0, 0, 0], around: [0, 0, 0], below: [0, 0, 0] };

    const shapes = (list: Model[]) => {
      for (const model of list) {
        const strength = model.isSkyLit ? skyStrength * SKY : 0;
        gl.uniform3fv(places.skyAbove, sky.above.map((part) => part * strength));
        gl.uniform3fv(places.skyAround, sky.around.map((part) => part * strength));
        gl.uniform3fv(places.skyBelow, sky.below.map((part) => part * strength));
        gl.uniformMatrix4fv(places.model, false, model.matrix);
        gl.uniform4fv(places.color, model.color);
        gl.uniform1i(places.isLit, model.isLit);
        const texture = this.#images.get(model.image);
        gl.uniform1i(places.hasImage, texture ? 1 : 0);
        if (texture) {
          gl.bindTexture(gl.TEXTURE_2D, texture);
          const wrap = model.isRepeating ? gl.REPEAT : gl.CLAMP_TO_EDGE;
          gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrap);
          gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
        }
        this.#drawMesh(model.mesh);
      }
    };
    shapes(models.filter(({ color }) => color[3] === 1));
    // Clear things last, so that what is behind them is there already.
    gl.enable(gl.BLEND);
    gl.depthMask(false);
    shapes(models.filter(({ color }) => color[3] < 1));
    gl.depthMask(true);
    gl.disable(gl.BLEND);

    target.getContext("2d", { alpha: false })!.drawImage(this.#canvas, 0, this.#canvas.height - height, width, height, 0, 0, width, height);
  }

  #drawMesh(mesh: Mesh | undefined) {
    if (!mesh) return;
    this.#gl.bindVertexArray(mesh.shape);
    this.#gl.drawElements(this.#gl.TRIANGLES, mesh.count, this.#gl.UNSIGNED_INT, 0);
  }

  /** Draws how far everything is from the sun, in a square around what the camera sees nearby. */
  #drawShadows(models: Model[], toSun: Numbers, eye: Float32Array, back: Numbers, reach: number) {
    const gl = this.#gl;
    const half = reach * 0.62;
    const center = eye.map((part, index) => part - back[index] * reach * 0.45);
    const right = normalize(cross([0, 1, 0], toSun)), up = cross(toSun, right);
    const place = center.map((part, index) => part + toSun[index] * 200);
    // Whole steps of a pixel, so the edges of shadows don't crawl while the camera moves.
    const step = (2 * half) / SHADOW_SIZE;
    for (const axis of [right, up]) {
      const along = dot(axis, place), extra = along - Math.round(along / step) * step;
      for (let i = 0; i < 3; i++) place[i] -= axis[i] * extra;
    }
    const box = [1 / half, 0, 0, 0, 0, 1 / half, 0, 0, 0, 0, -1 / 200, 0, 0, 0, -1, 1];
    const sunView = multiply(box, viewFrom(right, up, toSun, place));

    gl.bindFramebuffer(gl.FRAMEBUFFER, this.#shadowBuffer);
    gl.viewport(0, 0, SHADOW_SIZE, SHADOW_SIZE);
    gl.clear(gl.DEPTH_BUFFER_BIT);
    gl.useProgram(this.#shadowProgram.program);
    gl.uniformMatrix4fv(this.#shadowProgram.places.sunView, false, sunView);
    for (const { mesh, isLit, color, matrix } of models) {
      if (!isLit || color[3] < 1) continue;
      gl.uniformMatrix4fv(this.#shadowProgram.places.model, false, matrix);
      this.#drawMesh(mesh);
    }
    return sunView;
  }
}

/** How bright a surface gets from one lux of sun, and from a white sky. Fitted to pictures from the iOS simulator. */
const SUN = 0.75 / 3200, SKY = 0.74;

// MARK: - Images

const toLinear = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);

/** Follows the commands in Sources/SwiftUI/Values/Drawing.swift. */
function paint(drawing: string) {
  const picture = document.createElement("canvas");
  const context = picture.getContext("2d", { willReadFrequently: true })!;
  for (const command of drawing.split("\n").filter(Boolean)) {
    const [name, ...rest] = command.split("\x1f");
    if (name === "size") [picture.width, picture.height] = rest.map(Number);
    if (name === "fill") {
      context.fillStyle = rest[0];
      context.fillRect(...(rest.slice(1).map(Number) as [number, number, number, number]));
    }
    if (name === "gradient") {
      const gradient = context.createLinearGradient(...(rest.slice(0, 4).map(Number) as [number, number, number, number]));
      for (let i = 4; i < rest.length; i += 2) gradient.addColorStop(Number(rest[i]), rest[i + 1]);
      context.fillStyle = gradient;
      context.fillRect(0, 0, picture.width, picture.height);
    }
    if (name === "text") {
      const [color, font, left, top, text] = rest;
      context.fillStyle = color;
      context.font = font.replace(/^font:/, "").split(";")[0];
      context.textBaseline = "top";
      context.fillText(text, Number(left), Number(top));
    }
  }
  return picture;
}

/** The light that a sky gives to a surface that looks up, sideways or down. */
function measureSky(picture: HTMLCanvasElement): SkyLight {
  const { width, height } = picture;
  const { data } = picture.getContext("2d")!.getImageData(0, 0, width, height);
  const light: SkyLight = { above: [0, 0, 0], around: [0, 0, 0], below: [0, 0, 0] };
  const rows = 32, turns = 16;
  for (let row = 0; row < rows; row++) for (let turn = 0; turn < turns; turn++) {
    const up = (0.5 - (row + 0.5) / rows) * Math.PI, around = (turn / turns) * 2 * Math.PI;
    const at = (Math.floor(((row + 0.5) / rows) * height) * width + Math.floor((turn / turns) * width)) * 4;
    const direction = [Math.cos(up) * Math.cos(around), Math.sin(up)];
    const share = (Math.cos(up) * (Math.PI / rows) * ((2 * Math.PI) / turns)) / Math.PI;
    for (const [side, facing] of [["above", direction[1]], ["around", direction[0]], ["below", -direction[1]]] as const) {
      if (facing > 0) for (let i = 0; i < 3; i++) light[side][i] += toLinear(data[at + i] / 255) * facing * share;
    }
  }
  return light;
}

/** The functions Swift calls. `memory` returns the app's memory, and `find` the element of a scene. */
export function sceneFunctions(memory: () => WebAssembly.Memory, find: (scene: number) => HTMLCanvasElement | null) {
  let renderer: Renderer | undefined;
  const get = () => (renderer ??= new Renderer());
  return {
    scene_mesh(id: number, corners: number, cornerCount: number, triangles: number, count: number) {
      get().addMesh(id, new Float32Array(memory().buffer, corners, cornerCount * 8), new Uint32Array(memory().buffer, triangles, count));
    },
    scene_image(id: number, drawing: number, length: number) { get().addImage(id, decoder.decode(new Uint8Array(memory().buffer, drawing, length))); },
    scene_draw(id: number, numbers: number, count: number) {
      const target = find(id);
      if (target?.clientWidth) get().draw(target, new Float32Array(memory().buffer, numbers, count));
    },
  };
}
