Pod::Spec.new do |s|
  s.name             = 'smart_keyboard_windows'
  s.version          = '2.0.0'
  s.summary          = 'Desktop keyboard correction bridge for Sahh.'
  s.description      = <<-DESC
Native keyboard monitoring and correction bridge used by Sahh on macOS.
                       DESC
  s.homepage         = 'https://example.invalid/sahh'
  s.license          = { :type => 'MIT', :text => 'Copyright 2026 Sahh' }
  s.author           = { 'Sahh' => 'dev@example.invalid' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '10.14'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
