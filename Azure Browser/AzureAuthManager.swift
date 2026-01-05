//
//  AzureAuthManager.swift
//  Azure Browser
//
//  Created by Giovanni Bejarasco on 1/4/26.
//

import Foundation
import AuthenticationServices
import Combine

/// Manager for handling Azure AD authentication
@MainActor
class AzureAuthManager: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published var isAuthenticated = false
    @Published var accessToken: String?
    @Published var userName: String?
    @Published var errorMessage: String?
    
    // Store the session to prevent deallocation
    private var authSession: ASWebAuthenticationSession?
    
    // Azure AD Configuration
    // Replace these with your actual Azure AD app registration values
    private let clientId = "a5c06fbd-0c5b-4d33-916e-0062e49ca601" // From Azure AD App Registration
    private let tenantId = "e0f08fd5-db36-486c-abf8-b510fd977634" // Your Azure AD Tenant ID (or "common" for multi-tenant)
    private let redirectUri = "msauth.com.hungrytravelingfamily.Azure-Browser://auth" // Must match what's registered in Azure
    
    // Azure Management API scope
    private let scope = "https://management.azure.com/.default"
    
    func signIn() async {
        // Build the authorization URL
        let authURL = buildAuthorizationURL()
        
        // Create and store the authentication session
        authSession = ASWebAuthenticationSession(
            url: authURL,
            callbackURLScheme: "msauth.com.hungrytravelingfamily.Azure-Browser"
        ) { [weak self] callbackURL, error in
            guard let self = self else { return }
            
            if let error = error {
                let nsError = error as NSError
                if nsError.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                    Task { @MainActor in
                        self.errorMessage = "Sign in was canceled"
                    }
                } else {
                    Task { @MainActor in
                        self.errorMessage = "Authentication error: \(error.localizedDescription)"
                    }
                }
                print("Authentication error: \(error.localizedDescription)")
                return
            }
            
            guard let callbackURL = callbackURL else {
                Task { @MainActor in
                    self.errorMessage = "No callback URL received"
                }
                print("No callback URL received")
                return
            }
            
            Task { @MainActor in
                await self.handleCallback(url: callbackURL)
            }
        }
        
        // Set preferences
        authSession?.prefersEphemeralWebBrowserSession = false
        authSession?.presentationContextProvider = self
        
        // Start the session
        guard let session = authSession else { return }
        _ = session.start()
    }
    
    // MARK: - ASWebAuthenticationPresentationContextProviding
    
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if os(macOS)
        return NSApplication.shared.windows.first ?? ASPresentationAnchor()
        #else
        return UIApplication.shared.windows.first ?? ASPresentationAnchor()
        #endif
    }
    
    private func buildAuthorizationURL() -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "login.microsoftonline.com"
        components.path = "/\(tenantId)/oauth2/v2.0/authorize"
        
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "response_mode", value: "query"),
            URLQueryItem(name: "state", value: UUID().uuidString)
        ]
        
        let url = components.url!
        return url;
    }
    
    private func handleCallback(url: URL) async {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems else {
            errorMessage = "Invalid callback URL"
            return
        }
        
        // Check for error in callback
        if let error = queryItems.first(where: { $0.name == "error" })?.value {
            errorMessage = "Authorization error: \(error)"
            return
        }
        
        // Extract authorization code
        guard let code = queryItems.first(where: { $0.name == "code" })?.value else {
            errorMessage = "No authorization code received"
            return
        }
        
        // Exchange code for access token
        await exchangeCodeForToken(code: code)
    }
    
    private func exchangeCodeForToken(code: String) async {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "login.microsoftonline.com"
        components.path = "/\(tenantId)/oauth2/v2.0/token"
        
        guard let url = components.url else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let bodyParams = [
            "client_id": clientId,
            "scope": scope,
            "code": code,
            "redirect_uri": redirectUri,
            "grant_type": "authorization_code"
        ]
        
        let bodyString = bodyParams.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" }.joined(separator: "&")
        request.httpBody = bodyString.data(using: .utf8)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                errorMessage = "Invalid response from server"
                return
            }
            
            // Log the response for debugging
            print("Token exchange status code: \(httpResponse.statusCode)")
            if let responseString = String(data: data, encoding: .utf8) {
                print("Token exchange response: \(responseString)")
            }
            
            if httpResponse.statusCode != 200 {
                // Try to parse error response
                if let errorResponse = try? JSONDecoder().decode(AzureErrorResponse.self, from: data) {
                    errorMessage = "Token exchange failed: \(errorResponse.error) - \(errorResponse.errorDescription ?? "")"
                } else {
                    errorMessage = "Token exchange failed with status \(httpResponse.statusCode)"
                }
                return
            }
            
            let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
            self.accessToken = tokenResponse.accessToken
            self.isAuthenticated = true
            
            // Decode token to get user info
            if let claims = decodeJWT(token: tokenResponse.accessToken) {
                self.userName = claims["name"] as? String ?? claims["preferred_username"] as? String
            }
            
        } catch {
            errorMessage = "Token exchange error: \(error.localizedDescription)"
            print("Token exchange error: \(error)")
        }
    }
    
    func signOut() {
        accessToken = nil
        isAuthenticated = false
        userName = nil
        errorMessage = nil
    }
    
    // Helper to decode JWT token (basic implementation)
    private func decodeJWT(token: String) -> [String: Any]? {
        let segments = token.components(separatedBy: ".")
        guard segments.count > 1 else { return nil }
        
        var base64String = segments[1]
        // Add padding if needed
        let remainder = base64String.count % 4
        if remainder > 0 {
            base64String += String(repeating: "=", count: 4 - remainder)
        }
        
        guard let data = Data(base64Encoded: base64String),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        
        return json
    }
}

// MARK: - Token Response Model
struct TokenResponse: Codable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    let scope: String?
    let refreshToken: String?
    
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
        case refreshToken = "refresh_token"
    }
}
// MARK: - Azure Error Response Model
struct AzureErrorResponse: Codable {
    let error: String
    let errorDescription: String?
    let errorCodes: [Int]?
    let timestamp: String?
    let traceId: String?
    let correlationId: String?
    
    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
        case errorCodes = "error_codes"
        case timestamp
        case traceId = "trace_id"
        case correlationId = "correlation_id"
    }
}

