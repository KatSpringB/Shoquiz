//
//  QuizListView.swift
//  QuizListView
//
//  Created by kat on 11/22/26.
//


import SwiftUI

struct QuizListView: View {
    @EnvironmentObject var store: WatchStore
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.quizzes.isEmpty {
                    ScrollView {
                        VStack(spacing: 8) {
                            Image(systemName: "applewatch.radiowaves.left.and.right")
                                .font(.title)
                            Text("No quizzes yet")
                                .font(.headline)
                            Text("Send quizzes from the Shoquiz app on your iPhone, or tap + to make one here.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)

                            Button {
                                store.addDemoQuiz()
                            } label: {
                                Label("Add Demo Quiz", systemImage: "plus")
                            }
                            .tint(.blue)
                        }
                        .padding()
                    }
                } else {
                    List {
                        ForEach(store.quizzes) { item in
                            QuizRow(item: item)
                        }
                    }
                }
            }
            .navigationTitle("Shoquiz")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        QuizMakerWatchView()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New Quiz")
                }
            }
            .navigationDestination(for: WatchQuizItem.self) { item in
                QuizRunView(item: item)
            }
        }
        .onOpenURL { url in
            guard let file = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "file" })?.value,
                  let item = store.quizzes.first(where: { $0.id == file })
            else { return }
            path = NavigationPath()
            path.append(item)
        }
    }
}

private struct QuizRow: View {
    let item: WatchQuizItem
    @EnvironmentObject var store: WatchStore
    @State private var path = NavigationPath()
    @State private var colorIndex: Int
    @State private var symbolIndex: Int

    init(item: WatchQuizItem) {
        self.item = item
        _colorIndex = State(initialValue: WatchQuizStyle.colorIndex(for: item.id))
        _symbolIndex = State(initialValue: WatchQuizStyle.symbolIndex(for: item.id))
    }

    var body: some View {
        NavigationLink(value: item) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(WatchQuizStyle.colors[colorIndex])
                    .frame(width: 32, height: 32)
                    .overlay {
                        WatchQuizStyle.symbols[symbolIndex].image
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white)
                    }

                Text(item.title)
                    .font(.headline)
                    .lineLimit(2)
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                colorIndex = (colorIndex + 1) % WatchQuizStyle.colors.count
                WatchQuizStyle.setColorIndex(colorIndex, for: item.id)
                store.publishToWidgets()
            } label: {
                Label("Color", systemImage: "paintpalette.fill")
            }
            .tint(WatchQuizStyle.colors[(colorIndex + 1) % WatchQuizStyle.colors.count])

            Button {
                symbolIndex = (symbolIndex + 1) % WatchQuizStyle.symbols.count
                WatchQuizStyle.setSymbolIndex(symbolIndex, for: item.id)
                store.publishToWidgets()
            } label: {
                Label("Symbol", systemImage: "sparkles")
            }
            .tint(.purple)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                WatchQuizStyle.clear(item.id)
                store.delete(item)
            } label: {
                Label("Delete", systemImage: "trash.fill")
            }
        }
    }
}
