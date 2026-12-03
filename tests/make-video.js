// tests/make-video.js -- write a short silent test movie with AVFoundation
//   osascript -l JavaScript tests/make-video.js /path/to/out.mov [width height [sound.wav]]
// 2 seconds of H.264 at 30 fps (160x120 unless a size is given), with the
// sound from an audio file if one is given, so the video tools have something
// to work on without any extra software.
ObjC.import('AVFoundation'); ObjC.import('CoreVideo'); ObjC.import('CoreMedia');
function run(argv) {
  var C = function (name) { return $.NSClassFromString(name); };
  var w = +argv[1] || 160, h = +argv[2] || 120, fps = 30, frames = 60;
  var writer = C('AVAssetWriter').assetWriterWithURLFileTypeError(
    $.NSURL.fileURLWithPath(argv[0]), 'com.apple.quicktime-movie', null);
  var input = C('AVAssetWriterInput').assetWriterInputWithMediaTypeOutputSettings('vide',
    $({ AVVideoCodecKey: 'avc1', AVVideoWidthKey: w, AVVideoHeightKey: h }));
  var adaptor = C('AVAssetWriterInputPixelBufferAdaptor')
    .assetWriterInputPixelBufferAdaptorWithAssetWriterInputSourcePixelBufferAttributes(input, $());
  writer.addInput(input);
  var reader = null, readerOut = null, audioIn = null;
  if (argv[3]) {   // copy the sound file's samples in as they are
    var sound = C('AVURLAsset').URLAssetWithURLOptions($.NSURL.fileURLWithPath(argv[3]), $());
    reader = C('AVAssetReader').assetReaderWithAssetError(sound, null);
    readerOut = C('AVAssetReaderTrackOutput').assetReaderTrackOutputWithTrackOutputSettings(
      sound.tracksWithMediaType('soun').objectAtIndex(0), $());
    reader.addOutput(readerOut);
    audioIn = C('AVAssetWriterInput').assetWriterInputWithMediaTypeOutputSettings('soun', $());
    writer.addInput(audioIn);
    reader.startReading;
  }
  writer.startWriting;
  writer.startSessionAtSourceTime($.CMTimeMake(0, fps));
  if (audioIn) {
    for (;;) {
      var sample = readerOut.copyNextSampleBuffer;
      if (reader.status != 1) break;   // no longer reading: that was the end
      while (!audioIn.readyForMoreMediaData) delay(0.01);
      audioIn.appendSampleBuffer(sample);
    }
    audioIn.markAsFinished;
  }
  for (var i = 0; i < frames; i++) {
    while (!input.readyForMoreMediaData) delay(0.01);
    var buffer = Ref();
    $.CVPixelBufferCreate(null, w, h, 1111970369 /* 'BGRA' */, null, buffer);
    adaptor.appendPixelBufferWithPresentationTime(buffer[0], $.CMTimeMake(i, fps));
  }
  input.markAsFinished;
  var done = false;
  writer.finishWritingWithCompletionHandler(function () { done = true; });
  for (var n = 0; !done && n < 200; n++) delay(0.05);
  if (writer.status != 2) throw new Error('could not write the movie');
  return '';
}
