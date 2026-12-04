Pod::Spec.new do |s|
  s.name             = 'viorik_juce_dsp'
  s.version          = '1.0.0'
  s.summary          = 'Viorik cross-platform JUCE 8 (8.0.17-security) full audio engine & DSP via dart:ffi.'
  s.description      = 'Compiles JUCE 8 CoreAudio output, MP3/AAC/M4A/FLAC/WAV decoding, ResamplingAudioSource, and real-time DSP into iOS Runner.'
  s.homepage         = 'https://viorik.app'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Viorik' => 'support@viorik.app' }

  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'Flutter'
  s.platform = :ios, '14.0'

  s.prepare_command = <<-CMD
    if [ ! -d ".juce/JUCE/modules/juce_dsp" ]; then
      mkdir -p .juce
      if command -v curl >/dev/null 2>&1; then
        curl -fsSL "https://github.com/juce-framework/JUCE/archive/refs/tags/8.0.17-security.tar.gz" -o .juce/juce.tar.gz \
          && tar -xzf .juce/juce.tar.gz -C .juce \
          && mv .juce/JUCE-8.0.17-security .juce/JUCE \
          && rm -f .juce/juce.tar.gz || true
      fi
    fi
  CMD

  s.frameworks = 'Foundation', 'Security', 'Accelerate', 'AudioToolbox', 'AVFoundation', 'CoreAudio', 'CoreMIDI', 'QuartzCore'
  s.libraries = 'c++'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'CLANG_CXX_LIBRARY' => 'libc++',
    'GCC_SYMBOLS_PRIVATE_EXTERN' => 'NO',
    'HEADER_SEARCH_PATHS' => '"$(PODS_TARGET_SRCROOT)/../src" "$(PODS_TARGET_SRCROOT)/.juce/JUCE/modules"',
    'OTHER_CPLUSPLUSFLAGS' => '$(inherited) -DJUCE_GLOBAL_MODULE_SETTINGS_INCLUDED=1 -DJUCE_STANDALONE_APPLICATION=0 -DJUCE_WEB_BROWSER=0 -DJUCE_USE_CURL=0 -DJUCE_USE_MP3AUDIOFORMAT=1 -DJUCE_USE_FLAC=1 -DJUCE_USE_OGGVORBIS=1 -DJUCE_DSP_ENABLE_SNAP_TO_ZERO=1 -DJUCE_DISPLAY_SPLASH_SCREEN=0 -DJUCE_REPORT_APP_USAGE=0 -fvisibility=default'
  }
end
