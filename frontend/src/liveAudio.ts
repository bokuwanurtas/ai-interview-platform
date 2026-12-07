// Browser counterpart of the mobile `record` + `flutter_pcm_sound` pair used for Gemini Live:
// microphone -> 16 kHz mono PCM16 chunks, and 24 kHz mono PCM16 playback with a "drained" signal.

export class LiveError extends Error {}

const captureWorklet = `
class PcmCapture extends AudioWorkletProcessor {
  process(inputs) {
    const channel = inputs[0] && inputs[0][0];
    if (channel) this.port.postMessage(channel.slice(0));
    return true;
  }
}
registerProcessor('pcm-capture', PcmCapture);
`;

const targetRate = 16000;
const chunkSamples = 1600; // 100 ms at 16 kHz

export function toBase64(bytes: Uint8Array) {
  let binary = '';
  for (let start = 0; start < bytes.length; start += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(start, start + 0x8000));
  }
  return btoa(binary);
}

export function fromBase64(text: string) {
  const binary = atob(text);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index++) bytes[index] = binary.charCodeAt(index);
  return bytes;
}

/** Streams the microphone as base64 PCM16 little-endian at 16 kHz. */
export class Microphone {
  private pending: number[] = [];
  private position = 0;
  private output: number[] = [];

  private constructor(
    private readonly stream: MediaStream,
    private readonly context: AudioContext,
    private readonly onChunk: (base64Pcm: string) => void,
  ) {}

  static async start(onChunk: (base64Pcm: string) => void): Promise<Microphone> {
    let stream: MediaStream;
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true, channelCount: 1 },
        video: false,
      });
    } catch {
      throw new LiveError('Нужен доступ к микрофону. Разрешите его в настройках браузера.');
    }
    const context = new AudioContext();
    const microphone = new Microphone(stream, context, onChunk);
    try {
      const url = URL.createObjectURL(new Blob([captureWorklet], { type: 'application/javascript' }));
      try {
        await context.audioWorklet.addModule(url);
      } finally {
        URL.revokeObjectURL(url);
      }
      const source = context.createMediaStreamSource(stream);
      const node = new AudioWorkletNode(context, 'pcm-capture');
      node.port.onmessage = (event: MessageEvent<Float32Array>) => microphone.accept(event.data);
      source.connect(node);
      await context.resume();
    } catch {
      microphone.stop();
      throw new LiveError('Не удалось получить аудио с микрофона.');
    }
    return microphone;
  }

  /** Downsamples by averaging each window of input samples, then emits 100 ms PCM16 chunks. */
  private accept(input: Float32Array) {
    const ratio = this.context.sampleRate / targetRate;
    for (const sample of input) this.pending.push(sample);
    while (this.position + ratio <= this.pending.length) {
      const from = Math.floor(this.position);
      const to = Math.max(from + 1, Math.floor(this.position + ratio));
      let sum = 0;
      for (let index = from; index < to; index++) sum += this.pending[index];
      this.output.push(sum / (to - from));
      this.position += ratio;
    }
    const consumed = Math.floor(this.position);
    this.pending = this.pending.slice(consumed);
    this.position -= consumed;

    while (this.output.length >= chunkSamples) {
      const samples = this.output.splice(0, chunkSamples);
      const pcm = new DataView(new ArrayBuffer(samples.length * 2));
      samples.forEach((value, index) => {
        const clamped = Math.max(-1, Math.min(1, value));
        pcm.setInt16(index * 2, clamped < 0 ? clamped * 0x8000 : clamped * 0x7fff, true);
      });
      this.onChunk(toBase64(new Uint8Array(pcm.buffer)));
    }
  }

  stop() {
    this.stream.getTracks().forEach((track) => track.stop());
    void this.context.close().catch(() => {});
  }
}

/** Plays 24 kHz PCM16 chunks back to back and reports when everything queued has been heard. */
export class Player {
  private readonly context = new AudioContext();
  private nextStart = 0;
  private active = 0;

  constructor(private readonly onDrained: () => void) {}

  resume() {
    return this.context.resume();
  }

  play(bytes: Uint8Array) {
    const frames = Math.floor(bytes.byteLength / 2);
    if (frames < 1) return;
    const view = new DataView(bytes.buffer, bytes.byteOffset, frames * 2);
    const buffer = this.context.createBuffer(1, frames, 24000);
    const channel = buffer.getChannelData(0);
    for (let index = 0; index < frames; index++) channel[index] = view.getInt16(index * 2, true) / 0x8000;
    const source = this.context.createBufferSource();
    source.buffer = buffer;
    source.connect(this.context.destination);
    const start = Math.max(this.context.currentTime, this.nextStart);
    source.start(start);
    this.nextStart = start + buffer.duration;
    this.active++;
    source.onended = () => {
      this.active--;
      if (this.active === 0) this.onDrained();
    };
  }

  close() {
    void this.context.close().catch(() => {});
  }
}
