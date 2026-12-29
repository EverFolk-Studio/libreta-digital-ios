import Foundation
import Testing
@testable import Hucha

@Suite("BackgroundRefreshScheduler")
struct BackgroundRefreshSchedulerTests {

    @Test("El expirationHandler cancela el trabajo desde un hilo en segundo plano")
    func expirationHandlerCancelsFromBackgroundThread() async {
        let work = Task<Bool, Never> {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
            }
            return false
        }
        let handler = BackgroundRefreshScheduler.makeExpirationHandler(cancelling: work)
        await Task.detached {
            handler()
        }.value
        let result = await work.value
        #expect(work.isCancelled)
        #expect(result == false)
    }
}
