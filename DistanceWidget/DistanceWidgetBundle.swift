//
//  DistanceWidgetBundle.swift
//  DistanceWidget
//
//  Created by Ankur on 2026-02-26.
//

import WidgetKit
import SwiftUI

@main
struct DistanceWidgetBundle: WidgetBundle {
    var body: some Widget {
        DistanceWidget()
        DistanceWidgetControl()
        DistanceWidgetLiveActivity()
    }
}
