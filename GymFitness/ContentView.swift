//
//  ContentView.swift
//  GymFitness
//
//  Created by Vaibhav Gupta on 01/12/25.
//

import SwiftUI
import AVFoundation

struct ContentView: View {
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            LiveWorkoutView()
                .tabItem {
                    Label("Train", systemImage: "figure.walk.motion")
                }
                .tag(0)

            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "chart.bar.xaxis")
                }
                .tag(1)

            ProfileView()
                .tabItem {
                    Label("Profile", systemImage: "person.crop.circle")
                }
                .tag(2)

            InfoView()
                .tabItem {
                    Label("Safety", systemImage: "exclamationmark.triangle")
                }
                .tag(3)
        }
        .tint(.green)
    }
}

struct LiveWorkoutView: View {
    @StateObject private var poseDetector = PoseDetector()
    @State private var exercise: ExerciseType = .squat
    @State private var isMuted: Bool = false
    @State private var usingFrontCamera: Bool = false

    var body: some View {
        ZStack(alignment: .top) {
            CameraView(session: poseDetector.session())
                .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Choose Exercise")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(exercise.displayName)
                            .font(.headline)
                    }

                    Spacer()

                    Button {
                        usingFrontCamera.toggle()
                        poseDetector.toggleCamera()
                    } label: {
                        Image(systemName: usingFrontCamera ? "camera.rotate" : "camera")
                            .foregroundStyle(.white)
                            .padding(8)
                            .background(.black.opacity(0.5))
                            .clipShape(Circle())
                    }

                    Button {
                        isMuted.toggle()
                    } label: {
                        Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .foregroundStyle(.white)
                            .padding(8)
                            .background(.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .background(.ultraThinMaterial)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if !ExerciseType.beginnerExercises.isEmpty {
                            Text("Beginner")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.trailing, 4)
                        }
                        ForEach(ExerciseType.beginnerExercises) { ex in
                            ExerciseChip(exercise: ex, isSelected: ex == exercise) {
                                exercise = ex
                                poseDetector.setExercise(ex)
                            }
                        }
                        if !ExerciseType.standardExercises.isEmpty {
                            Text("Intermediate")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 12)
                                .padding(.trailing, 4)
                        }
                        ForEach(ExerciseType.standardExercises) { ex in
                            ExerciseChip(exercise: ex, isSelected: ex == exercise) {
                                exercise = ex
                                poseDetector.setExercise(ex)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }

                Spacer()

                StatusBannerView(quality: poseDetector.formQuality, text: poseDetector.statusText)
                    .padding(.bottom, 32)
            }
        }
        .onAppear {
            poseDetector.configure(exercise: exercise)
        }
    }
}

final class CameraPreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        return layer as! AVCaptureVideoPreviewLayer
    }
}

struct CameraView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> UIView {
        let view = CameraPreviewView(frame: .zero)
        view.backgroundColor = .black
        let layer = view.videoPreviewLayer
        layer.session = session
        layer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let previewView = uiView as? CameraPreviewView else { return }
        let layer = previewView.videoPreviewLayer
        if layer.session !== session {
            layer.session = session
        }
        layer.videoGravity = .resizeAspectFill
    }
}

struct StatusBannerView: View {
    let quality: FormQuality
    let text: String

    private var backgroundColor: Color {
        switch quality {
        case .good: return Color.green.opacity(0.9)
        case .warning: return Color.yellow.opacity(0.9)
        case .bad: return Color.red.opacity(0.9)
        }
    }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.black)
            .padding()
            .frame(maxWidth: .infinity)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal)
    }
}

struct ExerciseChip: View {
    let exercise: ExerciseType
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                Text(exercise.displayName)
            }
            .font(.caption)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(isSelected ? Color.green.opacity(0.9) : Color.black.opacity(0.6))
            .foregroundStyle(isSelected ? Color.black : Color.white)
            .clipShape(Capsule())
        }
    }

    private var iconName: String {
        switch exercise {
        case .bodyweightSquat, .squat: return "figure.strengthtraining.traditional"
        case .wallSit: return "figure.seated.side.right"
        case .reverseLunge, .lunge: return "figure.walk.motion"
        case .kneePushUp, .pushUp: return "figure.strengthtraining.functional"
        case .hipHingeDrill, .deadlift: return "figure.deadlift"
        case .benchPress: return "dumbbell"
        }
    }
}

struct DashboardView: View {
    @StateObject private var history = HistoryStore.shared

    private var todayScore: Double {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let todaySummaries = history.summaries(forLast: 1).filter {
            calendar.startOfDay(for: $0.date) == today
        }
        guard !todaySummaries.isEmpty else { return 0 }
        return todaySummaries.map { $0.averageScore }.reduce(0, +) / Double(todaySummaries.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        StatCard(title: "Daily Score", value: Int(todayScore), subtitle: "/ 100")
                        StatCard(title: "Streak", value: history.currentStreakDays(), subtitle: "days")
                    }

                    Text("Recent Workouts")
                        .font(.headline)
                        .padding(.horizontal)

                    ForEach(history.summaries(forLast: 7)) { summary in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(summary.exercise.displayName)
                                    .font(.subheadline.bold())
                                Text(summary.date, style: .date)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(Int(summary.averageScore))")
                                .font(.title3.bold())
                            Text("pts")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.horizontal)
                    }

                    Text("Muscles Trained (last 7 days)")
                        .font(.headline)
                        .padding(.horizontal)

                    HStack {
                        TagView(text: "Legs")
                        TagView(text: "Glutes")
                        TagView(text: "Back")
                        TagView(text: "Chest")
                        TagView(text: "Core")
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 16)
                }
                .padding(.top)
            }
            .background(
                LinearGradient(
                    colors: [Color.black, Color.gray.opacity(0.9)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
            .navigationTitle("Dashboard")
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color.black, for: .navigationBar)
            .foregroundStyle(.white)
        }
    }
}

struct StatCard: View {
    let title: String
    let value: Int
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(value)")
                    .font(.title.bold())
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 4)
    }
}

struct TagView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(Color.white.opacity(0.1))
            .clipShape(Capsule())
    }
}

struct InfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Safety Reminder")
                    .font(.title.bold())

                Text("Consult a professional trainer. This app is a guide to improve form and prevent injury.")
                    .font(.body)

                Text("How It Works")
                    .font(.headline)

                Text("""
This app uses on-device pose estimation to estimate joint angles in real time using your iPhone camera. \
It compares your angles against exercise-specific guidelines and gives you color-coded feedback:
""")

                VStack(alignment: .leading, spacing: 8) {
                    Label("Green – Correct posture", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Label("Yellow – Slight correction suggested", systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.yellow)
                    Label("Red – Incorrect posture, adjust immediately", systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                }

                Text("Privacy")
                    .font(.headline)

                Text("""
All processing happens on your device. We do not store or upload video. \
Only anonymized angle metrics are stored locally to help you track progress over time.
""")
            }
            .padding()
        }
    }
}

struct ProfileView: View {
    @AppStorage("userName") private var userName: String = ""
    @AppStorage("userEmail") private var userEmail: String = ""
    @AppStorage("userExperience") private var userExperience: String = "Beginner"
    @AppStorage("userGoal") private var userGoal: String = "Improve form"
    @State private var weight: String = ""
    @State private var height: String = ""
    @State private var savedMessage: String?

    private let experienceLevels = ["Beginner", "Intermediate", "Advanced"]

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Basic Info")) {
                    TextField("Full Name", text: $userName)
                        .textContentType(.name)
                    TextField("Email (optional)", text: $userEmail)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                }

                Section(header: Text("Body Metrics (optional)")) {
                    HStack {
                        TextField("Weight", text: $weight)
                            .keyboardType(.decimalPad)
                        Text("kg")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        TextField("Height", text: $height)
                            .keyboardType(.decimalPad)
                        Text("cm")
                            .foregroundStyle(.secondary)
                    }
                }

                Section(header: Text("Training")) {
                    Picker("Experience level", selection: $userExperience) {
                        ForEach(experienceLevels, id: \.self) { level in
                            Text(level).tag(level)
                        }
                    }

                    TextField("Goal (e.g. Better squats, avoid knee pain)", text: $userGoal)
                }

                if let message = savedMessage {
                    Section {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                }

                Section {
                    Button {
                        saveProfile()
                    } label: {
                        HStack {
                            Spacer()
                            Text("Save Profile")
                                .bold()
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Your Profile")
        }
    }

    private func saveProfile() {
        // Weight/height are optional for now; just show a confirmation.
        withAnimation {
            savedMessage = "Profile saved. We'll use this to tailor form guidance to your level."
        }
    }
}

#Preview {
    ContentView()
}

