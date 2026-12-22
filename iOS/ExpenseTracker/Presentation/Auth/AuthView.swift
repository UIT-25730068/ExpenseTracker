import SwiftUI

@MainActor
struct AuthView: View {
    @State private var viewModel: AuthViewModel
    @FocusState private var focus: Field?

    private enum Field { case email, password, confirm }

    init(viewModel: AuthViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var vm = viewModel

        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: "creditcard.and.123")
                        .font(.system(size: 56))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("Expense Tracker").font(.largeTitle.bold())
                    Text("Keep track of where your money goes.")
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 32)

                Picker("Mode", selection: $vm.mode) {
                    ForEach(AuthViewModel.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 16) {
                    FormField(error: vm.emailError) {
                        TextField("Email", text: $vm.email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .email)
                            .submitLabel(.next)
                            .onSubmit { focus = .password }
                    }
                    FormField(error: vm.passwordError) {
                        SecureField("Password", text: $vm.password)
                            .textContentType(vm.mode == .login ? .password : .newPassword)
                            .focused($focus, equals: .password)
                            .submitLabel(vm.mode == .login ? .go : .next)
                            .onSubmit { vm.mode == .login ? submit() : (focus = .confirm) }
                    }
                    if vm.mode == .register {
                        FormField(error: vm.confirmPasswordError) {
                            SecureField("Confirm password", text: $vm.confirmPassword)
                                .textContentType(.newPassword)
                                .focused($focus, equals: .confirm)
                                .submitLabel(.go)
                                .onSubmit { submit() }
                        }
                    }
                }

                if let message = vm.formError {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Error: \(message)")
                }

                Button(action: submit) {
                    ZStack {
                        Text(vm.mode.rawValue).opacity(vm.isLoading ? 0 : 1)
                        if vm.isLoading { ProgressView() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!vm.canSubmit)
            }
            .padding(24)
            .frame(maxWidth: 480) // comfortable on iPad / landscape
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: vm.mode) { vm.modeChanged() }
    }

    private func submit() {
        focus = nil
        Task { await viewModel.submit() }
    }
}

/// Text-field chrome with an inline error line.
private struct FormField<Content: View>: View {
    let error: String?
    let content: Content

    init(error: String?, @ViewBuilder content: () -> Content) {
        self.error = error
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            content
                .padding(12)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(error == nil ? Color.clear : Color.red, lineWidth: 1)
                }
            if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }
    }
}
