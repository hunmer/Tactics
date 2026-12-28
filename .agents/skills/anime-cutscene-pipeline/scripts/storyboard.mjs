import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';

const { values, positionals } = parseArgs({
  options: { prompts: { type: 'string' }, app: { type: 'string' }, out: { type: 'string' } },
  allowPositionals: true,
});
if (!values.prompts || !values.app || !positionals.length)
  throw Error('用法：node storyboard.mjs --prompts 总档.md --app video_storyboard目录 [--out 输出目录] CV00 [CV01 …]');
const root = dirname(resolve(values.prompts));
const out = resolve(values.out || root);
const src = name => pathToFileURL(resolve(values.app, 'src', name)).href;
const { normalize, generation, videoDurations } = await import(src('model.js'));
const { batchPlan } = await import(src('batch.js'));
const doc = readFileSync(values.prompts, 'utf8').replaceAll('\r', '');
const prefix = doc.match(/^\[STYLE_PREFIX\]\n(.+)$/m)?.[1];
const suffix = doc.match(/^\[PARAMS_LOCK\]\n(.+)$/m)?.[1];
if (!prefix || !suffix) throw Error('提示词总档缺少 STYLE_PREFIX 或 PARAMS_LOCK');
const resolution = '854x480';

function videoAsset(base, id) {
  const key = id + '_kling45_480p';
  const file = join(root, base + '_videos', key + '.mp4');
  if (!existsSync(file)) return null;
  const { streams: [stream] } = JSON.parse(execFileSync('ffprobe', ['-v', 'error',
    '-select_streams', 'v:0', '-show_entries', 'stream=width,height,duration', '-of', 'json', file]));
  const duration = Number(stream?.duration);
  // 原样片会多出约一帧。素材保留实际时长，时间线使用对应的生成秒数。
  if (!stream?.width || !stream.height || !Number.isFinite(duration) || Math.abs(duration - Math.round(duration)) > 0.1)
    throw Error(file + ' 需核对视频流和原始时长');
  return { id: key, name: key + '.mp4', type: 'video', generated: true,
    resolution: stream.width + 'x' + stream.height, duration,
    url: file };
}

function durationOf(base, id, block, prompt, video) {
  const specified = block.match(/^- 时长[：:]\s*([\d.]+)\s*秒/m)?.[1];
  const ranges = [...prompt.matchAll(/（([\d.]+)[-–]([\d.]+)秒）/g)];
  let last = 0;
  for (const [, start, end] of ranges) {
    if (+start !== last || +end <= last) throw Error(base + '/' + id + ' 镜头时间不连续');
    last = +end;
  }
  const durations = [Number(specified), last].filter(Boolean);
  if (video) durations.push(Math.round(video.duration));
  if (new Set(durations).size !== 1 || !videoDurations.includes(String(durations[0])))
    throw Error(base + '/' + id + ' 时长缺失、冲突或超出模型选项：' + durations.join('/'));
  return durations[0];
}

function frame(base, id, end, text) {
  const key = id + (end ? '_02_end' : '_01_start');
  const file = join(root, base + '_keyframes', key + '.png');
  const png = readFileSync(file);
  const webp = execFileSync('cwebp', ['-quiet', '-q', '92', file, '-o', '-'], { maxBuffer: 32 * 1024 ** 2 });
  return {
    id: key, name: id + (end ? ' · 尾帧' : ' · 首帧'), type: 'image',
    resolution: png.readUInt32BE(16) + 'x' + png.readUInt32BE(20), duration: 0,
    imagePrompt: [prefix, text, suffix].join(' '), url: 'data:image/webp;base64,' + webp.toString('base64'),
  };
}

function shot(base, block) {
  const id = block.split('\n')[0].trim();
  const fields = [...block.matchAll(/^- \*\*(MJ 首帧|MJ 尾帧|Kling)[^\n]*\n[ \t]+`([^`]+)`[ \t]*$/gm)];
  if (!/^[A-Za-z0-9_]+$/.test(id) || fields.map(m => m[1]).join() !== 'MJ 首帧,MJ 尾帧,Kling')
    throw Error(base + '/' + id + ' 需按顺序填写首帧、尾帧和视频提示词');
  const [first, last, prompt] = fields.map(m => m[2].trim());
  if (!first || !last || !prompt) throw Error(base + '/' + id + ' 提示词为空');
  const video = videoAsset(base, id);
  const duration = durationOf(base, id, block, prompt, video);
  const assets = [frame(base, id, false, first), frame(base, id, true, last)];
  const subtitle = [...prompt.matchAll(/「([^」]+)」/g)].map(m => m[1]).join('\n');
  const videoPrompt = { prompt, assetIds: assets.map(a => a.id), mode: 'frames2video',
    model: 'kling-v4-5', quality: '480', enableSound: 'on', aspect: '16:9', duration: String(duration) };
  return { assets, video, clip: { id, duration, resolution, sourceId: video?.id ?? assets[0].id,
    imagePrompt: assets[0].imagePrompt, videoPrompt, subtitle } };
}

function build(title, shots, note) {
  let start = 0;
  const clips = shots.map(({ clip }) => {
    const row = { ...clip, start };
    start += clip.duration;
    return row;
  });
  const frames = shots.flatMap(s => s.assets);
  const videos = shots.map(s => s.video).filter(Boolean);
  const assets = [...frames, ...videos];
  const notes = [note, clips.length + ' 段，' + frames.length + ' 张首尾帧，' + videos.length + ' 个视频，共 ' + start + ' 秒。',
    '16:9 · Kling 4.5 Preview · 480p · 原声开启。已有视频可直接预览，重新生成请选择「仅生成视频」。',
    ...clips.map(c => c.id + ' · ' + c.start + '–' + (c.start + c.duration) + ' 秒')].filter(Boolean).join('\n');
  const project = { title, resolution, notes, tracks: { video: true, subtitles: true, music: false },
    assets, clips, music: null };
  const p = normalize(project);
  batchPlan(p, clips.map(c => c.id), { action: 'video' });
  for (const [i, c] of p.clips.entries()) {
    if (c.sourceId !== (shots[i].video?.id ?? shots[i].assets[0].id))
      throw Error(title + '/' + c.id + ' 画面素材不匹配');
    const { refs, input } = generation(c, p.assets);
    if (refs[0].id !== c.id + '_01_start' || refs[1].id !== c.id + '_02_end' ||
        input.mode !== 'frames2video' || input.model !== 'kling-v4-5' || input.duration !== String(c.duration))
      throw Error(title + '/' + c.id + ' 生成参数不匹配');
  }
  return project;
}

const files = new Map();
for (const cv of new Set(positionals.map(v => v.toUpperCase()))) {
  if (!/^CV[0-9]+$/.test(cv)) throw Error('无效的分镜编号 ' + cv);
  const sections = doc.split(/^## /m).filter(s => s.startsWith(cv + ' · '));
  if (sections.length !== 1) throw Error('未找到唯一章节 ' + cv);
  const [head, ...blocks] = sections[0].split(/^### /m);
  const title = cv + '《' + head.split(/[（\n]/)[0].slice(cv.length + 3).trim() + '》';
  const count = head.match(/(\d+)\s*帧/);
  if (!blocks.length || (count && +count[1] !== blocks.length * 2)) throw Error(cv + ' 分镜数量不符');
  const base = cv.toLowerCase();
  const shots = blocks.map(block => shot(base, block));
  const variants = [];
  if (cv === 'CV05') {
    variants.push(['main', '战前主段', /^C\d+$/], ['end_a', '走向 A · 神权国胜出', /^CA\d+$/],
      ['end_b', '走向 B · 帝国胜出', /^CB\d+$/]);
  }
  if (cv === 'CV09') {
    for (const [i, name] of ['断脉之誓', '微光代价', '断裂的和约', '孤王之愿'].entries())
      variants.push(['e' + (i + 1), 'E' + (i + 1) + ' · ' + name, new RegExp('^E' + (i + 1) + '_')]);
  }
  const note = cv === 'CV05' ? '分支合集。C01–C05 为主段，CA 和 CB 为互斥结局，请分别导出。' :
    cv === 'CV09' ? '四结局合集。E1–E4 分别导出。' : '';
  files.set(base + '_storyboard.json', build(title, shots, note));
  for (const [key, label, pattern] of variants) {
    const subset = shots.filter(s => pattern.test(s.clip.id));
    files.set(base + '_' + key + '_storyboard.json', build(title + ' · ' + label, subset, label));
  }
}

mkdirSync(out, { recursive: true });
for (const name of files.keys()) {
  if (existsSync(join(out, name))) throw Error(name + ' 已存在，请用 --out 指定新目录');
}
for (const [name, project] of files) {
  writeFileSync(join(out, name), JSON.stringify(project, null, 2) + '\n', { flag: 'wx' });
  console.log(name, project.title, project.clips.length + ' 段', project.assets.filter(a => a.type === 'video').length + ' 个视频',
    project.clips.reduce((t, c) => t + c.duration, 0) + 's');
}
