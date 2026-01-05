# Azure Browser - Setup Instructions

## Overview
Azure Browser is an iOS/macOS app that allows you to authenticate with Azure AD and browse your Azure resources.

## Setup Steps

### 1. Register an Application in Azure AD

1. Go to the [Azure Portal](https://portal.azure.com)
2. Navigate to **Azure Active Directory** → **App registrations** → **New registration**
3. Configure your app:
   - **Name**: Azure Browser (or your preferred name)
   - **Supported account types**: Choose the appropriate option for your use case
   - **Redirect URI**: 
     - Platform: `Mobile and desktop applications`
     - URI: `msauth.YOUR_BUNDLE_ID://auth` (replace YOUR_BUNDLE_ID with your app's bundle identifier)

4. After registration, note down:
   - **Application (client) ID** - You'll need this for `clientId`
   - **Directory (tenant) ID** - You'll need this for `tenantId`

### 2. Configure API Permissions

1. In your app registration, go to **API permissions**
2. Click **Add a permission** → **Azure Service Management**
3. Select **Delegated permissions**
4. Check **user_impersonation**
5. Click **Add permissions**
6. (Optional) Click **Grant admin consent** if you have admin rights

### 3. Configure Authentication

1. In your app registration, go to **Authentication**
2. Under **Mobile and desktop applications**, ensure your redirect URI is added
3. Under **Advanced settings**, enable **Allow public client flows** (set to Yes)

### 4. Update the Code

Open `AzureAuthManager.swift` and update these values:

```swift
private let clientId = "YOUR_CLIENT_ID" // From step 1
private let tenantId = "YOUR_TENANT_ID" // From step 1 (or "common" for multi-tenant)
private let redirectUri = "msauth.YOUR_BUNDLE_ID://auth" // Your actual bundle ID
```

### 5. Configure Info.plist

Add the following to your app's `Info.plist`:

```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>msauth</string>
        </array>
        <key>CFBundleURLName</key>
        <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    </dict>
</array>
```

### 6. Build and Run

1. Build and run your app
2. Tap "Sign in with Microsoft"
3. Complete the authentication flow
4. View your Azure resources and subscriptions!

## Features

- **Secure Authentication**: Uses ASWebAuthenticationSession for secure OAuth 2.0 authentication
- **Resource Listing**: View all Azure resources across all your subscriptions
- **Subscription Management**: See all your Azure subscriptions
- **Resource Details**: View resource type, location, and tags
- **Refresh**: Manually refresh your resource list

## Troubleshooting

### "Invalid redirect URI" error
- Make sure the redirect URI in Azure AD matches exactly what's in your code
- The bundle identifier should match your Xcode project settings

### "AADSTS50011: No reply address is registered"
- Check that you've configured the redirect URI in Azure AD
- Verify the URL scheme is properly configured in Info.plist

### "Unable to fetch resources"
- Verify API permissions are granted
- Check that your Azure account has access to subscriptions and resources
- Make sure you granted the Azure Service Management permission

### Token expiration
- The current implementation doesn't handle token refresh automatically
- If you get unauthorized errors, sign out and sign in again
- For production apps, implement refresh token logic

## Platform Support

This app uses `ASWebAuthenticationSession` which is available on:
- iOS 12.0+
- macOS 10.15+
- Mac Catalyst 13.0+

## Security Notes

- Never commit your client ID or tenant ID to public repositories
- Consider using Xcode build configurations for sensitive values
- Access tokens are stored in memory only and cleared on sign out
- For production apps, consider using the Keychain for secure token storage

## Next Steps

To enhance this app, consider:
- Implementing token refresh with refresh tokens
- Adding Keychain storage for tokens
- Implementing resource detail views
- Adding resource filtering and search
- Supporting resource management operations (start/stop VMs, etc.)
- Adding offline caching of resource data
