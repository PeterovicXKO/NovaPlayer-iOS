platform :ios, '16.0'
project 'NovaPlayer.xcodeproj'
use_frameworks!

target 'NovaPlayer' do
  # VLC spielt auch MPEG-TS und MKV, die Apples eigener Player nicht kann
  pod 'MobileVLCKit', '~> 3.6.0'

  target 'NovaPlayerTests' do
    inherit! :search_paths
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |t|
    t.build_configurations.each do |c|
      c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '16.0'
    end
  end
end
