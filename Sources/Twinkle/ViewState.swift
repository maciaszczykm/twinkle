// A view's own state, without SwiftUI's @State macro.

import SwiftUI

/// What a view keeps between redraws, such as whether the pointer is over it. It is used like
/// SwiftUI's own: `@ViewState private var hovered = false`.
///
/// `@State` itself is a macro whose plugin comes only with Xcode. Twinkle has to build with the
/// Command Line Tools alone, so this wraps the `State` value underneath, which needs no macro.
@propertyWrapper
struct ViewState<Value>: DynamicProperty {
  private let state: State<Value>

  init(wrappedValue: Value) {
    state = State(initialValue: wrappedValue)
  }

  var wrappedValue: Value {
    get { state.wrappedValue }
    nonmutating set { state.wrappedValue = newValue }
  }
}
