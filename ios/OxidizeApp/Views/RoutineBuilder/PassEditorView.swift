import SwiftUI

struct PassEditorView: View {
    @Bindable var vm: RoutineBuilderViewModel
    let passIdx: Int

    // Rows are tied to the exercise itself, not its position, so a row that is
    // removed or shifted can never read or write another exercise's data.
    private var pass: Pass? { vm.passes.indices.contains(passIdx) ? vm.passes[passIdx] : nil }
    private var exercises: [Exercise] { pass?.exercises ?? [] }
    private var finishers: [Exercise] { pass?.finishers ?? [] }

    private func index(of exercise: Exercise, isFinisher: Bool) -> Int? {
        (isFinisher ? finishers : exercises).firstIndex { $0.id == exercise.id }
    }

    private func binding(for exercise: Exercise, isFinisher: Bool) -> Binding<Exercise> {
        Binding(
            get: {
                guard let i = index(of: exercise, isFinisher: isFinisher) else { return exercise }
                return isFinisher ? vm.passes[passIdx].finishers[i] : vm.passes[passIdx].exercises[i]
            },
            set: { newValue in
                guard let i = index(of: exercise, isFinisher: isFinisher) else { return }
                if isFinisher { vm.passes[passIdx].finishers[i] = newValue }
                else { vm.passes[passIdx].exercises[i] = newValue }
            }
        )
    }

    var body: some View {
        List {
            // Pass description
            Section {
                HStack {
                    Text("Namn:")
                        .font(.mono(size: 13))
                        .foregroundStyle(Theme.fgSecondary)
                    TextField("Max 8 tecken", text: Binding(
                        get: { pass?.name ?? "" },
                        set: { if pass != nil { vm.passes[passIdx].name = String($0.prefix(8)) } }
                    ))
                    .font(.mono(size: 13))
                    .foregroundStyle(Theme.fgPrimary)
                }
                .listRowBackground(Theme.bgCard)
                HStack {
                    Text("Beskrivning:")
                        .font(.mono(size: 13))
                        .foregroundStyle(Theme.fgSecondary)
                    TextField("T.ex. Rygg · Axlar", text: Binding(
                        get: { pass?.description ?? "" },
                        set: { if pass != nil { vm.passes[passIdx].description = $0 } }
                    ))
                    .font(.mono(size: 13))
                    .foregroundStyle(Theme.fgPrimary)
                }
                .listRowBackground(Theme.bgCard)
            }

            // Exercises
            Section {
                ForEach(exercises) { exercise in
                    ExerciseRowView(
                        exercise: binding(for: exercise, isFinisher: false),
                        isFinisher: false,
                        onRemove: {
                            guard let index = index(of: exercise, isFinisher: false) else { return }
                            vm.removeExercise(passIdx: passIdx, exerciseIdx: index, isFinisher: false)
                        },
                        onSuperset: {
                            guard let index = index(of: exercise, isFinisher: false) else { return }
                            vm.supersetExerciseIdx = index
                            vm.showSupersetPicker = true
                        },
                        onUnlinkSuperset: {
                            guard let index = index(of: exercise, isFinisher: false) else { return }
                            vm.unlinkSuperset(exerciseIdx: index)
                        }
                    )
                    .listRowBackground(Theme.bgCard)
                }

                Button {
                    vm.addingToFinishers = false
                    vm.showExerciseSearch = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 12))
                        Text("LÄGG TILL ÖVNING")
                            .font(.mono(size: 11, weight: .medium))
                            .tracking(1)
                    }
                    .foregroundStyle(Theme.accentA)
                }
                .listRowBackground(Theme.bgCard)
            } header: {
                Text("ÖVNINGAR")
                    .font(.mono(size: 11, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(Theme.fgMuted)
            }

            // Finishers
            Section {
                ForEach(finishers) { exercise in
                    ExerciseRowView(
                        exercise: binding(for: exercise, isFinisher: true),
                        isFinisher: true,
                        onRemove: {
                            guard let index = index(of: exercise, isFinisher: true) else { return }
                            vm.removeExercise(passIdx: passIdx, exerciseIdx: index, isFinisher: true)
                        }
                    )
                    .listRowBackground(Theme.bgCard)
                }

                Button {
                    vm.addingToFinishers = true
                    vm.showExerciseSearch = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 12))
                        Text("LÄGG TILL FINISHER")
                            .font(.mono(size: 11, weight: .medium))
                            .tracking(1)
                    }
                    .foregroundStyle(Theme.accentB)
                }
                .listRowBackground(Theme.bgCard)
            } header: {
                Text("FINISHERS")
                    .font(.mono(size: 11, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(Theme.fgMuted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bgPrimary)
        .sheet(isPresented: $vm.showSupersetPicker) {
            SupersetPickerSheet(vm: vm, passIdx: passIdx)
        }
    }
}
