//
//  FocusLiveActivityExtensionBundle.swift
//  FocusLiveActivityExtension
//
//  Created by 陳秉豐 on 2026/4/19.
//

import WidgetKit
import SwiftUI

@main
struct FocusLiveActivityExtensionBundle: WidgetBundle {
    var body: some Widget {
        FocusLiveActivityExtension()
        FocusLiveActivityWidget()  // 取代自動生成的 placeholder
    }
}
