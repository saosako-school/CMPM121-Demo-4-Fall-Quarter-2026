from pathlib import Path

import math
import random
import struct
import wave

sfx = Path(__file__).resolve().parent.parent / "sfx"
crash = sfx / "crash.wav"
score = sfx / "score.wav"
level_select = sfx / "level_select.wav"

def make_crash_wave():
    bitrate = 22050
    num_frames = int(bitrate * 0.45)
    data = bytearray()
    for i in range(num_frames):
        t = float(i) / bitrate
        env = math.exp(-t * 8.5)
        thud = math.sin(math.tau * (110.0 * math.exp(-t * 4.0)) * t) * 0.65
        clink = math.sin(math.tau * 1480.0 * t) * math.exp(-t * 18.0) * 0.3
        noise = random.uniform(-0.35, 0.35) * math.exp(-t * 11.0)
        sample = int((thud + clink + noise) * env * 28000.0)
        if sample > 32767:
            sample = 32767
        elif sample < -32767:
            sample = -32767
        data.extend(struct.pack("<h", sample))
    with wave.open(str(crash), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(bitrate)
        wav.writeframes(data)

def make_score_noise():
    bitrate = 22050
    low_note = 660
    high_note = 990
    low_num_frames = int(bitrate * 0.1)
    high_num_frames = int(bitrate * 0.3)
    samples = []
    data = bytearray()
    for i in range(low_num_frames):
        t = i / bitrate
        smoothing = min(1.0, i / 100, (low_num_frames - i) / 300)
        sample = math.sin(math.tau * low_note * t)
        sample *= smoothing * 0.5
        samples.append(sample * 32767)
    for i in range(high_num_frames):
        t = i / bitrate
        smoothing = min(1.0, i / 100, (high_num_frames - i) / 300)
        sample = math.sin(math.tau * high_note * t)
        sample *=  smoothing * 0.5
        samples.append(sample * 32767)
    with wave.open(str(score), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(bitrate)
        data = b"".join(struct.pack("<h", int(s)) for s in samples)
        wav.writeframes(data)
# need to write function to make sounds bc these reuse a lot of the same code
# its 7 am tho, so this can wait

def make_level_select_noise():
    bitrate = 22050
    low_note = 600
    high_note = 620
    low_num_frames = int(bitrate * 0.1)
    high_num_frames = int(bitrate * 0.1)
    samples = []
    data = bytearray()
    for i in range(low_num_frames):
        t = i / bitrate
        thud = math.sin(math.tau * (110.0 * math.exp(-t * 4.0)) * t) * 0.65
        smoothing = min(1.0, i / 100, (low_num_frames - i) / 300)
        sample = math.sin(math.tau * low_note * t)
        sample *= smoothing * 0.5 * thud
        samples.append(sample * 32767)
    for i in range(high_num_frames):
        t = i / bitrate
        thud = math.sin(math.tau * (110.0 * math.exp(-t * 4.0)) * t) * 0.65
        smoothing = min(1.0, i / 100, (high_num_frames - i) / 300)
        sample = math.sin(math.tau * high_note * t)
        sample *=  smoothing * 0.5 * thud
        samples.append(sample * 32767)
    with wave.open(str(level_select), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(bitrate)
        data = b"".join(struct.pack("<h", int(s)) for s in samples)
        wav.writeframes(data)




def main():
    make_crash_wave()
    make_score_noise()
    make_level_select_noise()

if __name__ == "__main__":
    main()
