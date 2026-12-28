# Contributing to Daily Task and Reporting

Thank you for considering contributing to **Daily Task and Reporting**! Please follow the guidelines below when submitting issues or pull requests.

## Contribution Workflow

1. **Fork the repository** on GitHub.
2. **Clone your fork** locally:
   ```bash
   git clone https://github.com/<your-username>/Daily-Task-and-Reporting.git
   cd Daily-Task-and-Reporting
   ```
3. **Create a feature or fix branch** from `main`:
   ```bash
   git checkout -b feat/your-feature-name
   ```
4. **Install dependencies**:
   ```bash
   flutter pub get
   ```
5. **Make your changes**, following the lint rules configured in `analysis_options.yaml`.
6. **Verify your changes** before committing:
   ```bash
   flutter analyze
   flutter test
   ```
7. **Commit and push** your branch:
   ```bash
   git add .
   git commit -m "Describe your change concisely"
   git push origin feat/your-feature-name
   ```
8. **Open a Pull Request** against `main`, fill out the pull request checklist, and include screenshots for any UI changes.

## Code Quality & Linting

- Adhere strictly to the rules defined in `analysis_options.yaml`.
- Ensure `flutter analyze` passes with no new warnings or errors.
- Add or update tests and confirm `flutter test` passes locally.

## Reporting Bugs & Requesting Features

- Check existing issues before opening a new one.
- Use the provided issue templates in `.github/ISSUE_TEMPLATE/`.

## Code of Conduct

By participating in this project, you agree to abide by our [Code of Conduct](CODE_OF_CONDUCT.md).
