//
//  IncrementView.swift
//  IncrementView
//
//  Created by kat on 9/28/26.
//

#if targetEnvironment(macCatalyst)

    import SwiftUI

    struct WorksheetScannerView: View {
      @State private var count = 0

      var body: some View {
        VStack(spacing: 12) {
          Text("Count: \(count)")
          Button("Increment") { count += 1 }
        }
        .padding()
      }
    }
#endif
