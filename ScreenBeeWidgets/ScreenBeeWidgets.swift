import SwiftUI
import WidgetKit

@main
struct ScreenBeeWidgets: WidgetBundle {
    /// Register new widget types here too.
    var body: some Widget {
        CountdownWidget()
        QuoteWidget()
        PhotoWidget()
        CalendarWidget()
        ClockWidget()
        WeatherWidget()
        #if os(iOS)
        StepsWidget()
        #endif
    }
}
