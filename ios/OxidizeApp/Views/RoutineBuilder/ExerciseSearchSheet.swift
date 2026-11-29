import SwiftUI

struct ExerciseSearchSheet: View {
    @Bindable var vm: RoutineBuilderViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bgPrimary.ignoresSafeArea()

                VStack {
                    HStack {
                        TextField("Sök övning, t.ex. marklyft", text: $vm.searchQuery)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .darkInputStyle()
                            .onChange(of: vm.searchQuery) { vm.searchExercises() }
                    }
                    .padding()

                    if let message = vm.searchMessage {
                        Text(message)
                            .font(.mono(size: 12))
                            .foregroundStyle(Theme.fgSecondary)
                            .multilineTextAlignment(.center)
                            .padding()
                        Spacer()
                    } else {
                        List(vm.searchResults) { exercise in
                            Button {
                                vm.addExercise(from: exercise)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    if let thumbnail = exercise.imageURLs.first {
                                        AsyncImage(url: thumbnail) { phase in
                                            if let image = phase.image {
                                                image.resizable().scaledToFill()
                                            } else {
                                                Theme.bgPrimary
                                            }
                                        }
                                        .frame(width: 72, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                    }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name)
                                        .font(.mono(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.fgPrimary)

                                    if !exercise.primary.isEmpty {
                                        Text(exercise.primary.joined(separator: ", "))
                                            .font(.mono(size: 11))
                                            .foregroundStyle(Theme.fgSecondary)
                                    }

                                    if let equipment = exercise.equipment {
                                        Text(equipment)
                                            .font(.mono(size: 11))
                                            .foregroundStyle(Theme.fgMuted)
                                    }
                                }
                                }
                            }
                            .listRowBackground(Theme.bgCard)
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("SÖK ÖVNING")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Stäng") { dismiss() }
                        .foregroundStyle(Theme.accentA)
                }
            }
        }
    }
}
