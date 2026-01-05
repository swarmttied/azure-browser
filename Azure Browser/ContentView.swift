//
//  ContentView.swift
//  Azure Browser
//
//  Created by Giovanni Bejarasco on 1/4/26.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var authManager = AzureAuthManager()
    @State private var resources: [AzureResource] = []
    @State private var subscriptions: [AzureSubscription] = []
    @State private var isLoadingResources = false
    @State private var selectedTab = 0
    
    private let resourceService = AzureResourceService()
    
    var body: some View {
        NavigationStack {
            if authManager.isAuthenticated {
                authenticatedView
            } else {
                loginView
            }
        }
    }
    
    // MARK: - Login View
    
    private var loginView: some View {
        VStack(spacing: 30) {
            Spacer()
            
            Image(systemName: "cloud.fill")
                .font(.system(size: 80))
                .foregroundStyle(.blue.gradient)
            
            Text("Azure Browser")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Text("Sign in to view your Azure resources")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            Button {
                Task {
                    await authManager.signIn()
                    if authManager.isAuthenticated {
                        await loadResources()
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "person.circle.fill")
                    Text("Sign in with Microsoft")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.blue.gradient)
                .cornerRadius(12)
            }
            .padding(.horizontal, 40)
            
            if let errorMessage = authManager.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding()
            }
            
            Spacer()
            
            Text("You'll be redirected to Microsoft's secure sign-in page")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .padding()
    }
    
    // MARK: - Authenticated View
    
    private var authenticatedView: some View {
        VStack(spacing: 0) {
            // User info header
            HStack {
                VStack(alignment: .leading) {
                    if let userName = authManager.userName {
                        Text(userName)
                            .font(.headline)
                    }
                    Text("Connected to Azure")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Button {
                    authManager.signOut()
                    resources = []
                    subscriptions = []
                } label: {
                    Text("Sign Out")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }
            .padding()
            .background(.ultraThinMaterial)
            
            // Tab picker
            Picker("View", selection: $selectedTab) {
                Text("Resources").tag(0)
                Text("Subscriptions").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()
            
            // Content
            if isLoadingResources {
                Spacer()
                ProgressView("Loading Azure resources...")
                Spacer()
            } else {
                if selectedTab == 0 {
                    resourcesListView
                } else {
                    subscriptionsListView
                }
            }
        }
        .navigationTitle("Azure Browser")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task {
                        await loadResources()
                    }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(isLoadingResources)
            }
        }
    }
    
    // MARK: - Resources List
    
    private var resourcesListView: some View {
        Group {
            if resources.isEmpty {
                ContentUnavailableView(
                    "No Resources Found",
                    systemImage: "tray",
                    description: Text("No Azure resources found in your subscriptions")
                )
            } else {
                List {
                    ForEach(resources) { resource in
                        ResourceRowView(resource: resource)
                    }
                }
                .listStyle(.inset)
            }
        }
    }
    
    // MARK: - Subscriptions List
    
    private var subscriptionsListView: some View {
        Group {
            if subscriptions.isEmpty {
                ContentUnavailableView(
                    "No Subscriptions",
                    systemImage: "creditcard",
                    description: Text("No Azure subscriptions found")
                )
            } else {
                List {
                    ForEach(subscriptions) { subscription in
                        SubscriptionRowView(subscription: subscription)
                    }
                }
                .listStyle(.inset)
            }
        }
    }
    
    // MARK: - Helper Methods
    
    private func loadResources() async {
        guard let accessToken = authManager.accessToken else { return }
        
        isLoadingResources = true
        defer { isLoadingResources = false }
        
        do {
            // Load subscriptions
            subscriptions = try await resourceService.fetchSubscriptions(accessToken: accessToken)
            
            // Load all resources
            resources = try await resourceService.fetchAllResources(accessToken: accessToken)
            
        } catch {
            authManager.errorMessage = "Failed to load resources: \(error.localizedDescription)"
        }
    }
}

// MARK: - Resource Row View

struct ResourceRowView: View {
    let resource: AzureResource
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: iconForResourceType(resource.resourceType))
                    .foregroundStyle(.blue)
                    .frame(width: 24)
                
                Text(resource.name)
                    .font(.headline)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Label(resource.resourceType, systemImage: "cube.box")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Label(resource.location, systemImage: "globe")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                if let tags = resource.tags, !tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(Array(tags.keys.prefix(3)), id: \.self) { key in
                                Text("\(key): \(tags[key] ?? "")")
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.blue.opacity(0.1))
                                    .cornerRadius(4)
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    private func iconForResourceType(_ type: String) -> String {
        let lowercased = type.lowercased()
        
        if lowercased.contains("virtualmachine") || lowercased.contains("vm") {
            return "server.rack"
        } else if lowercased.contains("storage") {
            return "externaldrive"
        } else if lowercased.contains("database") || lowercased.contains("sql") {
            return "cylinder"
        } else if lowercased.contains("network") {
            return "network"
        } else if lowercased.contains("web") || lowercased.contains("app") {
            return "app.dashed"
        } else if lowercased.contains("container") {
            return "shippingbox"
        } else {
            return "cube.box"
        }
    }
}

// MARK: - Subscription Row View

struct SubscriptionRowView: View {
    let subscription: AzureSubscription
    
    var body: some View {
        HStack {
            Image(systemName: "creditcard.fill")
                .foregroundStyle(.blue)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(subscription.displayName)
                    .font(.headline)
                
                Text(subscription.subscriptionId)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Text(subscription.state)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(subscription.state == "Enabled" ? Color.green.opacity(0.2) : Color.gray.opacity(0.2))
                .cornerRadius(8)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    ContentView()
}
