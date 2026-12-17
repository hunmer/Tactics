const { PNG } = require('pngjs')
const comps = (mask, w) => {
  let seen = new Uint8Array(mask.length),
    res = []
  for (let i = 0; i < mask.length; i++) {
    if (!mask[i] || seen[i]) continue
    let q = [i]
    seen[i] = 1
    for (let j of q)
      for (let k of [j + 1, j - 1, j - w, j + w])
        if (mask[k] && !seen[k] && Math.abs((k % w) - (j % w)) <= 1) {
          seen[k] = 1
          q.push(k)
        }
    res.push(q)
  }
  return res.sort((x, y) => y.length - x.length)
}

function box(a, x0, y0, x1, y1) {
  let l = x1,
    r = x0,
    t = y1,
    b = y0,
    c = 0
  for (let y = y0; y < y1; y++)
    for (let x = x0; x < x1; x++)
      if (a.data[(y * a.width + x) * 4 + 3] > 90) {
        l = Math.min(x, l)
        r = Math.max(r, x)
        t = Math.min(t, y)
        b = Math.max(b, y)
        c++
      }
  return { l, r, t, b, c, w: r - l + 1, h: b - t + 1 }
}
function cuts(a, N, vert, top = 0, bot = a.height, expected = N) {
  let m = vert ? a.height : a.width,
    arr = new Uint32Array(m)
  for (let y = top; y < bot; y++)
    for (let x = 0; x < a.width; x++)
      if (a.data[(y * a.width + x) * 4 + 3] > 90) arr[vert ? y : x]++
  let bands = []
  for (let i = 0; i < m; i++)
    if (arr[i] > 3) {
      if (!bands.length || i - bands.at(-1)[1] > 5) bands.push([i, i])
      else bands.at(-1)[1] = i
    }
  bands = bands.filter((x) => x[1] - x[0] > 8)
  if (!vert && bands.length < N && bands.length === expected)
    return [
      0,
      ...bands.slice(1).map((v, j) => Math.round((bands[j][1] + v[0]) / 2)),
      ...Array(N - bands.length + 1).fill(m),
    ]
  if (bands.length == N)
    return [0, ...bands.slice(1).map((v, j) => Math.round((bands[j][1] + v[0]) / 2)), m]
  let z = [0]
  for (let j = 1; j < N; j++) {
    let best = 1e8,
      loc
    for (let x = Math.round(((j - 0.28) * m) / N); x < ((j + 0.28) * m) / N; x++) {
      let s = (arr[x] + arr[x - 1]) * 500 + Math.abs(x - (j * m) / N)
      if (s < best) {
        best = s
        loc = x
      }
    }
    z.push(loc)
  }
  return [...z, m]
}

function normalize(a, g, valid) {
  let C = g.width / 64,
    R = g.height / 64,
    ys = cuts(a, R, true),
    out = new PNG({ width: C * 256, height: R * 256 }),
    bad = [],
    extra = [],
    edge = [],
    sizes = []
  for (let r = 0; r < R; r++) {
    let xs = cuts(
      a,
      C,
      false,
      ys[r],
      ys[r + 1],
      valid.filter((f) => Math.floor(f / C) === r).length,
    )
    for (let j = 0; j < C; j++) {
      let f = r * C + j,
        v = box(a, xs[j], ys[r], xs[j + 1], ys[r + 1]),
        u = box(g, j * 64, r * 64, (j + 1) * 64, (r + 1) * 64)
      if (!valid.includes(f)) {
        if (v.c > 200) extra.push(f)
        continue
      }
      if (v.c < 500 || v.c > (0.83 * a.width * a.height) / C / R || u.h <= 0) {
        bad.push(f)
        continue
      }
      if (v.l === xs[j] || v.r === xs[j + 1] - 1 || v.t === ys[r] || v.b === ys[r + 1] - 1)
        edge.push(f)
      let scale = Math.min((u.h * 4 + 5) / v.h, 248 / v.w, 248 / v.h),
        w = Math.round(v.w * scale),
        h = Math.round(v.h * scale),
        x0 = Math.max(2, Math.min(254 - w, Math.round(((u.l + u.r + 1) * 4 - w) / 2) - 256 * j)),
        y0 = Math.max(2, Math.min(254 - h, u.b * 4 + 3 - r * 256 - h + 1))
      sizes.push([w, h])
      for (let y = 0; y < h; y++)
        for (let x = 0; x < w; x++) {
          let sx = v.l + Math.floor(((x + 0.5) * v.w) / w),
            sy = v.t + Math.floor(((y + 0.5) * v.h) / h),
            k = 4 * ((r * 256 + y0 + y) * out.width + j * 256 + x0 + x)
          out.data.writeUInt32BE(a.data.readUInt32BE(4 * (sy * a.width + sx)), k)
        }
    }
  }

  return { out, bad, extra, edge, sizes }
}
const at = (w, C, f, i) =>
  4 * ((Math.floor(f / C) * w + Math.floor(i / w)) * w * C + (f % C) * w + (i % w))
function guide(s, C, f) {
  let mask = new Uint8Array(4096),
    x = 0,
    y = 0
  for (let i = 0; i < 4096; i++) {
    let c = s.data.readUInt32BE(at(64, C, f, i))
    if (c === 0x66b8ffff || c === 0xffe680ff) mask[i] = 1
  }
  let g = comps(mask, 64)[0]
  mask.fill(0)
  for (let i of g) {
    x += (i % 64) * 4 + 2
    y += (i >> 6) * 4 + 2
    mask[i] = 1
  }
  return [Math.round(x / g.length), Math.round(y / g.length)]
}
const N = 65536
function cut(n, a, C, f, id, [ox, oy], back, flat, maps, override) {
  let visible = [],
    dist = new Uint16Array(N),
    skin = new Uint8Array(N),
    tail = new Uint8Array(N),
    head = new Uint8Array(N),
    face = new Uint8Array(N)
  for (let i = 0; i < N; i++) {
    let j = at(256, C, f, i)
    if (!a.data[j + 3]) continue
    visible.push(i)
    if (a.data[j + 3] < 48) continue
    let r = a.data[j],
      g = a.data[j + 1],
      b = a.data[j + 2]
    dist[i] = Math.min(
      90,
      dist[i - 256] + 3 || 3,
      dist[i - 1] + 3 || 3,
      dist[i - 257] + 4 || 4,
      dist[i - 255] + 4 || 4,
    )
    if (r >= 174 && r - g >= 9 && r - g < 86 && g - b >= 3 && g - b < 63 && b >= 88 && r - b > 25)
      skin[i] = 1
    if (id === 'gold') tail[i] = r > b + 55 && g > b + 45 && r > 122
    if (id === 'purple') tail[i] = r > g + 22 && b > g + 10 && r > b + 7
    if (id === 'silver')
      tail[i] =
        (b > 103 && b >= r + 3 && b >= g && Math.abs(r - g) < 24) || (r > 202 && g > 202 && b > 212)
    if (id === 'white') tail[i] = r > 140 && g > 139 && b > 139 && Math.abs(r - b) < 31 && !skin[i]
  }
  let best = -1e4,
    X = ox,
    Y = oy
  for (let h = visible.length - 1; h >= 0; h--) {
    let i = visible[h]
    if (!dist[i]) continue
    dist[i] = Math.min(
      dist[i],
      dist[i + 256] + 3 || 3,
      dist[i + 1] + 3 || 3,
      dist[i + 257] + 4 || 4,
      dist[i + 255] + 4 || 4,
    )
    let x = i % 256,
      y = i >> 8,
      dx = x - ox,
      dy = y - oy
    let score = Math.min(dist[i], 82) - 0.028 * (dx * dx + dy * dy) - 0.42 * (flat ? dx : dy)
    if (score > best) {
      best = score
      X = x
      Y = y
    }
  }
  if (override) {
    if (
      !Array.isArray(override) ||
      override.length !== 2 ||
      !override.every((v) => Number.isInteger(v) && v >= 0 && v < 256)
    )
      throw new Error('无效头部中心，帧 ' + f)
    X = override[0]
    Y = override[1]
  }
  let R = Math.max(22, Math.min(33, dist[Y * 256 + X] / 3)),
    v = flat ? 1 : 256,
    u = flat ? 256 : 1,
    center = Y * 256 + X
  let top = 0
  while (top < 39 && dist[center - v * top]) top++
  if (top >= 17 && top < 39) R = Math.max(21, Math.min(33, (R + top) / 2))
  let neck = 0,
    min = 1e6
  for (let z = Math.round(R * 0.64); z <= R * 1.35; z++) {
    let width = 0
    for (let k = -31; k <= 31; k++) if (dist[center + v * z + u * k]) width++
    let score = width + 0.11 * (z - R * 0.94) ** 2
    if (score < min) {
      min = score
      neck = z
    }
  }
  let seeds = new Uint8Array(N)
  for (let i of visible) {
    let x = (i % 256) - X,
      y = (i >> 8) - Y,
      d = flat ? x : y,
      l = flat ? y : x
    if (d <= neck && d >= -R - 10 && Math.abs(l) < R + 8 && l * l + d * d < (R + 8) ** 2) {
      head[i] = 1
      if (skin[i] && d >= -12 && d <= neck && Math.abs(l) < R) seeds[i] = 1
    }
  }
  let g = comps(seeds, 256)[0]
  if (g && !back && g.length > 26) {
    let cx = Math.round(g.reduce((s, i) => s + (i % 256), 0) / g.length),
      cy = Math.round(g.reduce((s, i) => s + (i >> 8), 0) / g.length)
    for (let i of visible)
      if (head[i]) {
        let dx = (i % 256) - cx,
          dy = (i >> 8) - cy
        if (dx * dx + dy * dy < (skin[i] ? 546 : 178)) face[i] = 1
      }
  }
  for (let group of comps(tail, 256)) {
    if (group.length < 16 || !group.some((i) => head[i])) continue
    for (let i of group) {
      let dx = (i % 256) - X,
        dy = (i >> 8) - Y
      if (dx * dx + dy * dy > 93 ** 2) continue
      if (id === 'silver' && dy > neck + 4 && !back && Math.abs(dx) < 17) continue
      if (id === 'white' && dy > neck + 5 && (Math.abs(dx) < 18 || dy > 56)) continue
      head[i] = 1
    }
  }
  // Keep the raised forearm and glove in front of the head.
  let over = (n === 6 && f >= 19 && f <= 22) || (n === 7 && f >= 36 && f <= 38)
  if (over) {
    let slash = (n === 6 && f === 22) || (n === 7 && f === 38),
      high = (n === 6 && f === 21) || (n === 7 && f === 37)
    for (let i of visible)
      if (head[i]) {
        let x = (i % 256) - X,
          y = (i >> 8) - Y
        let arm = slash
          ? (Math.abs(x + y + (n === 6 ? 5 : 1)) < 11 && x < 24 && y < 30) ||
            (x > 7 && y < -14) ||
            (skin[i] && y < -6)
          : high
            ? (y < -18 && x < 16) || (x < -18 && y < 27) || (skin[i] && y < -12)
            : (x < -17 && y < 28) || (x < -9 && y < -15) || (skin[i] && y < -12)
        if (arm) head[i] = 0
      }
  }
  if (id === 'silver' && back)
    for (let i of visible) {
      let x = Math.abs((i % 256) - X),
        y = (i >> 8) - Y
      if ((y > 0 && y <= 49 && x < 30) || (y >= 0 && y < 34 && x < 32)) head[i] = 1
    }
  let remaining = new Uint8Array(N)
  for (let i of visible) if (!head[i]) remaining[i] = 1
  for (let group of comps(remaining, 256).slice(1)) {
    if (group.length > 140 || !group.some((i) => [1, -1, 256, -256].some((k) => head[i + k])))
      continue
    for (let i of group) head[i] = 1
  }
  let totals = [0, 0, 0]
  for (let i of visible) {
    let j = at(256, C, f, i),
      z = head[i] ? (face[i] ? 1 : 0) : 2
    maps[z].data.writeUInt32BE(a.data.readUInt32BE(j), j)
    totals[z]++
  }
  return { X, Y, neck, R, ox, oy, totals }
}

function split(n, a, g, torso, actions, color, fix = {}) {
  const C = g.width / 64,
    hair = new PNG(a),
    face = new PNG(a),
    suit = new PNG(a),
    out = new PNG(torso),
    stats = {},
    offsets = {}
  for (let act of actions)
    for (let f of act.frames) {
      const flat = fix[f]?.flat ?? (n === 3 && [3, 4, 5, 6, 10, 11, 12, 13].includes(f))
      const back = act.id.startsWith('diag_ne') || act.id.endsWith('_up') || act.id === 'stand_back'
      const pos = guide(g, C, f)
      const { X, Y } = (stats[f] = cut(
        n,
        a,
        C,
        f,
        color,
        pos,
        back,
        flat,
        [hair, face, suit],
        fix[f]?.center,
      ))
      offsets[f] = [X - pos[0], Y - pos[1]]
      // Extend the collar behind hair for the mixed preview only.
      for (let y = 0; y < 64; y++)
        for (let x = 0; x < 64; x++) {
          let px = x * 4 + 2,
            py = y * 4 + 2,
            u = flat ? py - Y : px - X,
            v = flat ? px - X : py - Y,
            j = 4 * ((Math.floor(f / C) * 64 + y) * torso.width + (f % C) * 64 + x)
          if (v < 16 || v > 74 || Math.abs(u) > 38 || (Math.abs(u) > 16 && torso.data[j + 3] < 128))
            continue
          let i = 4 * ((Math.floor(f / C) * 256 + py) * suit.width + (f % C) * 256 + px)
          if (hair.data[i + 3] < 50 && face.data[i + 3] < 50 && Math.abs(u) > 13) continue
          let step = flat ? 4 : suit.width * 4
          for (let k = 0; k < 52; k += 2) {
            let z = i + k * step
            if ((flat ? px : py) + k >= 255) break
            if (suit.data[z + 3] < 154) continue
            let sample = z
            for (let t = 2; t <= 8 && (flat ? px : py) + k + t < 256; t += 2)
              if (
                suit.data[z + t * step + 3] > 202 &&
                suit.data[z + t * step + 1] > suit.data[sample + 1]
              )
                sample = z + t * step
            out.data.writeUInt32BE(suit.data.readUInt32BE(sample), j)
            break
          }
        }
    }
  return { stats, offsets, images: { hair, face, outfit: suit, underlap: out } }
}
module.exports = { normalize, split, at, guide }
