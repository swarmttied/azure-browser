//
//  AzureResourceService.swift
//  Azure Browser
//
//  Created by Giovanni Bejarasco on 1/4/26.
//

import Foundation

/// Service for fetching Azure resources
class AzureResourceService {
    
    /// Fetch all subscriptions the user has access to
    func fetchSubscriptions(accessToken: String) async throws -> [AzureSubscription] {
        let url = URL(string: "https://management.azure.com/subscriptions?api-version=2022-12-01")!
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw AzureError.requestFailed
        }
        
        let subscriptionResponse = try JSONDecoder().decode(SubscriptionListResponse.self, from: data)
        return subscriptionResponse.value
    }
    
    /// Fetch all resources in a subscription
    func fetchResources(accessToken: String, subscriptionId: String) async throws -> [AzureResource] {
        let url = URL(string: "https://management.azure.com/subscriptions/\(subscriptionId)/resources?api-version=2021-04-01")!
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw AzureError.requestFailed
        }
        
        let resourceResponse = try JSONDecoder().decode(ResourceListResponse.self, from: data)
        return resourceResponse.value
    }
    
    /// Fetch all resources across all subscriptions
    func fetchAllResources(accessToken: String) async throws -> [AzureResource] {
        let subscriptions = try await fetchSubscriptions(accessToken: accessToken)
        
        var allResources: [AzureResource] = []
        
        for subscription in subscriptions {
            do {
                let resources = try await fetchResources(accessToken: accessToken, subscriptionId: subscription.subscriptionId)
                allResources.append(contentsOf: resources)
            } catch {
                print("Failed to fetch resources for subscription \(subscription.displayName): \(error)")
            }
        }
        
        return allResources
    }
}

// MARK: - Models

struct AzureSubscription: Codable, Identifiable {
    let subscriptionId: String
    let displayName: String
    let state: String
    
    var id: String { subscriptionId }
}

struct SubscriptionListResponse: Codable {
    let value: [AzureSubscription]
}

struct AzureResource: Codable, Identifiable {
    let id: String
    let name: String
    let type: String
    let location: String
    let tags: [String: String]?
    
    var resourceType: String {
        // Extract just the resource type (e.g., "virtualMachines" from "Microsoft.Compute/virtualMachines")
        type.components(separatedBy: "/").last ?? type
    }
    
    var provider: String {
        // Extract provider (e.g., "Microsoft.Compute" from "Microsoft.Compute/virtualMachines")
        type.components(separatedBy: "/").first ?? ""
    }
}

struct ResourceListResponse: Codable {
    let value: [AzureResource]
}

enum AzureError: Error, LocalizedError {
    case requestFailed
    case invalidResponse
    case unauthorized
    
    var errorDescription: String? {
        switch self {
        case .requestFailed:
            return "Failed to fetch Azure resources"
        case .invalidResponse:
            return "Invalid response from Azure"
        case .unauthorized:
            return "Unauthorized - please sign in again"
        }
    }
}
