// Runs only in WebKit's isolated client world. Both Reel presentations use the
// same transport. Keep the video reference private and report transport state only.
globalThis.bindReelTransport = (video, valid) => {
  const report = () => {
    if (!valid()) return;
    const seekable = video.seekable;
    const start = seekable.length ? seekable.start(0) : 0;
    const end = seekable.length ? seekable.end(seekable.length - 1) : 0;
    window.webkit.messageHandlers.focus.postMessage({
      action:'transport', paused:video.paused || video.ended, muted:video.muted || video.volume === 0,
      time:video.currentTime || 0, duration:Number.isFinite(video.duration) ? video.duration : 0,
      start, end
    });
  };
  globalThis.reportReelTransport = report;
  video.controls = false;
  for (const event of ['playing','pause','volumechange','timeupdate','durationchange','progress','seeked','loadedmetadata','ended']) {
    video.addEventListener(event, report);
  }
  globalThis.reelCommand = async (command, value) => {
    if (!valid()) return;
    if (command === 'toggle') {
      if (video.paused || video.ended) {
        if (video.ended) video.currentTime = 0;
        await video.play();
      } else video.pause();
    } else if (command === 'mute' || command === 'unmute') {
      const wasPlaying = !video.paused;
      video.muted = command === 'mute';
      if (!video.muted && video.volume === 0) video.volume = 1;
      if (wasPlaying && video.paused) await video.play();
    } else if (command === 'seek' || command === 'skip') {
      const ranges = video.seekable;
      if (!Number.isFinite(value) || !ranges.length) return;
      const target = command === 'skip' ? video.currentTime + value : value;
      video.currentTime = Math.max(ranges.start(0),Math.min(ranges.end(ranges.length - 1),target));
    }
    report();
  };
  report();
};
