import fs from 'node:fs';
import path from 'node:path';
import {pathToFileURL} from 'node:url';

// Host adapter only; downloaded upstream modules stay byte-identical.
(globalThis as any).ImageData = class {
  data: Uint8ClampedArray;
  width: number;
  height: number;
  constructor(data: Uint8ClampedArray, width: number, height: number) {
    this.data = data; this.width = width; this.height = height;
  }
};
const moduleRoot = process.argv[2];
const {getPerfectPixel} = await import(pathToFileURL(path.join(moduleRoot, 'perfectPixel.ts')).href);
const config = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
const input = fs.readFileSync(config.input);
const source = new (globalThis as any).ImageData(new Uint8ClampedArray(input), config.width, config.height);
const result = getPerfectPixel(source, config.options);
fs.writeFileSync(config.output, result.data);
fs.writeFileSync(config.output + '.json', JSON.stringify({width: result.width, height: result.height}));
console.log(JSON.stringify({width: result.width, height: result.height}));
