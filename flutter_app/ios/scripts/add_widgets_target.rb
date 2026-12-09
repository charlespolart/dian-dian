# Adds the home-screen widgets' extension to Runner.xcodeproj (chantier 12),
# and keeps it in step with the files of ios/DianDianWidgets. Idempotent: run
# it again after adding a file; a second run changes nothing.
#
#   P=/opt/homebrew/Cellar/cocoapods/1.17.0/libexec; GEM_HOME=$P \
#   GEM_PATH=$P:$(/opt/homebrew/opt/ruby/bin/ruby -e 'puts Gem.default_dir') \
#   /opt/homebrew/opt/ruby/bin/ruby flutter_app/ios/scripts/add_widgets_target.rb
require 'xcodeproj'

IOS = File.expand_path('..', __dir__)
NAME = 'DianDianWidgets'
TEAM = 'MKW79AHB7A'
BUNDLE_ID = 'app.mydiandian.widgets'
FONTS = %w[Silkscreen-Regular.ttf Silkscreen-Bold.ttf DotGothic16-Regular.ttf].freeze
# Compiled into the extension only: the bundle's @main, the timeline and the
# intent (WidgetKit's configuration). Every other Swift file is also compiled
# into RunnerTests, which tests the logic and renders the views.
EXTENSION_ONLY = %w[DianDianWidgets.swift Provider.swift TrackerIntent.swift ColorIntent.swift].freeze

project = Xcodeproj::Project.open(File.join(IOS, 'Runner.xcodeproj'))
runner = project.targets.find { |t| t.name == 'Runner' }
tests = project.targets.find { |t| t.name == 'RunnerTests' }

def group_for(parent, name, path)
  parent.children.find { |c| c.is_a?(Xcodeproj::Project::Object::PBXGroup) && c.display_name == name } ||
    parent.new_group(name, path)
end

def file_in(group, path, source_tree = '<group>')
  group.files.find { |f| f.path == path } || group.new_reference(path, source_tree)
end

def add_once(phase, ref)
  phase.add_file_reference(ref, true) unless phase.files_references.include?(ref)
end

# The extension's target.
ext = project.targets.find { |t| t.name == NAME } ||
      project.new_target(:app_extension, NAME, :ios, '17.0', project.products_group, :swift)

flutter_group = project.main_group.children.find { |c| c.display_name == 'Flutter' }
generated = flutter_group.files.find { |f| f.path == 'Flutter/Generated.xcconfig' }
abort 'Flutter/Generated.xcconfig is not in the Flutter group' unless generated
ext.build_configurations.each do |config|
  # Flutter's version and build number, not the Pods' settings of Runner.
  config.base_configuration_reference = generated
  s = config.build_settings
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = BUNDLE_ID
  s['INFOPLIST_FILE'] = "#{NAME}/Info.plist"
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = "#{NAME}/#{NAME}.entitlements"
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['DEVELOPMENT_TEAM'] = TEAM
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['SWIFT_EMIT_LOC_STRINGS'] = 'YES'
  s['LOCALIZATION_PREFERS_STRING_CATALOGS'] = 'YES'
end

# Its files.
group = group_for(project.main_group, NAME, NAME)
swift = Dir.glob(File.join(IOS, NAME, '*.swift')).map { |f| File.basename(f) }.sort
swift.each do |name|
  ref = file_in(group, name)
  add_once(ext.source_build_phase, ref)
  add_once(tests.source_build_phase, ref) unless EXTENSION_ONLY.include?(name)
end
%w[Info.plist DianDianWidgets.entitlements].each { |name| file_in(group, name) }
%w[Localizable.xcstrings PrivacyInfo.xcprivacy].each do |name|
  next unless File.exist?(File.join(IOS, NAME, name))

  add_once(ext.resources_build_phase, file_in(group, name))
end
# The app's own fonts, referenced where Flutter keeps them (not copied).
fonts = group_for(group, 'Fonts', nil)
FONTS.each { |font| add_once(ext.resources_build_phase, file_in(fonts, "../assets/fonts/#{font}", 'SOURCE_ROOT')) }

# The tests: every Swift file of RunnerTests, on iOS 17 (the widgets' views).
tests_group = project.main_group.children.find { |c| c.display_name == 'RunnerTests' }
Dir.glob(File.join(IOS, 'RunnerTests', '*.swift')).map { |f| File.basename(f) }.sort.each do |name|
  add_once(tests.source_build_phase, file_in(tests_group, name))
end
tests.build_configurations.each { |config| config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0' }

# Runner: the links' plugin and its privacy manifest.
runner_group = project.main_group.children.find { |c| c.display_name == 'Runner' }
add_once(runner.source_build_phase, file_in(runner_group, 'WidgetLinksPlugin.swift'))
add_once(runner.resources_build_phase, file_in(runner_group, 'PrivacyInfo.xcprivacy'))

# Runner embeds the extension, before « Thin Binary » (Xcode's « Cycle
# inside Runner » otherwise).
runner.add_dependency(ext) unless runner.dependencies.any? { |d| d.target == ext }
embed = runner.build_phases.find { |p| p.respond_to?(:name) && p.name == 'Embed Foundation Extensions' }
unless embed
  embed = project.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
  embed.name = 'Embed Foundation Extensions'
  embed.symbol_dst_subfolder_spec = :plug_ins
  thin = runner.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
  runner.build_phases.insert(thin, embed)
end
unless embed.files_references.include?(ext.product_reference)
  embed.add_file_reference(ext.product_reference, true).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end

# The widgets speak the app's four languages.
regions = project.root_object.known_regions
%w[fr zh-Hans zh-Hant].each { |r| regions << r unless regions.include?(r) }

project.save
puts "#{NAME}: #{swift.size} Swift files, embedded in Runner"
