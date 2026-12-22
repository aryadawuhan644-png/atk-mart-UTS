# ATK Mart Mobile

Flutter application for the ATK Mart online stationery store. The app supports
buyer and store-manager workflows and communicates with the Laravel API.

## Requirements

- Flutter SDK with Dart SDK compatible with `mobile/pubspec.yaml`
- Android Studio/emulator or Google Chrome
- A running ATK Mart API for server-backed workflows

## Setup

From this directory, install the Flutter dependencies:

```powershell
flutter pub get
```

Provide the API base URL at runtime with `--dart-define`; local configuration
files and credentials should not be committed.

Android emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
```

Chrome on the same computer as the local backend:

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
```

For a physical device, use the development computer's LAN IP address instead
of `127.0.0.1`. Release builds must use an HTTPS API URL.

## Main capabilities

- Buyer catalog, product details, cart, checkout, and order history
- Address management, delivery options, vouchers, wishlist, and product reviews
- Payment status and order notifications
- Store-manager dashboard, product management, and order management
- Cached data and offline-aware UI states

## Project layout

- `lib/api/`: API configuration, models, and repositories
- `lib/providers/`: Riverpod application state
- `lib/pages/`: buyer, manager, authentication, and notification screens
- `lib/theme/` and `lib/widgets/`: shared styling and UI components
- `test/`: unit and widget tests

## Validation

Run static analysis and the Flutter test suite from this directory:

```powershell
flutter analyze
flutter test
```
