require 'xcodeproj'

project_path = 'eatios.xcodeproj'
project = Xcodeproj::Project.open(project_path)

target = project.targets.first
group = project.main_group.find_subpath('eatios', true)

# Define files to add
files = [
  'Persistence.swift',
  'MainTabView.swift',
  'Models/CoreDataEntities.swift',
  'Views/LanSync/LanSyncView.swift',
  'Utils/SimpleHTTPServer.swift',
  'Utils/CachedAsyncImage.swift',
  'Models/LanSyncTypes.swift',
  'Models/TedTranscript.swift',
  'Utils/ArticleParser.swift',
  'Utils/TedRSSParser.swift',
  'ViewModels/ListeningViewModel.swift',
  'Views/Reading/AddArticleView.swift',
  'Views/Reading/ArticleDetailView.swift',
  'Views/Listening/ListeningView.swift',
  'Views/Camera/CameraView.swift',
  'Views/Profile/ProfileView.swift',
  'Views/Profile/WeightTrendView.swift',
  'Views/Profile/BloodPressureTrendView.swift',
  'Views/Profile/EventDetailPopup.swift',
  'eatios.xcdatamodeld'
]

files.each do |file_path|
  # Add file reference to group
  file_ref = group.new_reference(file_path)
  
  # Add file to target sources build phase
  unless target.source_build_phase.files_references.include?(file_ref)
    target.add_file_references([file_ref])
    puts "Added #{file_path}"
  else
    puts "Skipped #{file_path} (already exists)"
  end
end

# Set build settings
target.build_configurations.each do |config|
  config.build_settings['INFOPLIST_FILE'] = 'eatios/Info.plist'
  config.build_settings['GENERATE_INFOPLIST_FILE'] = 'NO'
end

# Remove ContentView if it exists in build phase (we are replacing it)
content_view = group.find_file_by_path('ContentView.swift')
if content_view
  target.source_build_phase.remove_file_reference(content_view)
  content_view.remove_from_project
  puts "Removed ContentView.swift"
end

project.save
puts "Project saved."
