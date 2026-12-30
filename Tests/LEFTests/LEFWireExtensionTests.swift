import Foundation
import Testing
import TechIR
@testable import LEF

@Suite("LEF wire extension at pins")
struct LEFWireExtensionTests {
    @Test(.timeLimit(.minutes(1)), arguments: ["ON", "OFF"])
    func policySurvivesEveryRoundTrip(_ value: String) throws {
        let source = Data("VERSION 5.7 ; NOWIREEXTENSIONATPIN \(value) ; END LIBRARY".utf8)
        let document = try LEFLibraryReader.read(source)
        #expect(document.wireExtensionAtPinIsDisabled == (value == "ON"))
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(document)) == document)
        let encoded = try JSONEncoder().encode(document)
        #expect(try JSONDecoder().decode(LEFDocument.self, from: encoded) == document)
        let library = try LEFTechIRConverter.toIRTechLibrary(document)
        #expect(library.wireExtensionAtPinIsDisabled == (value == "ON"))
    }

    @Test(.timeLimit(.minutes(1)))
    func absenceStaysAbsent() throws {
        let document = try LEFLibraryReader.read(Data("VERSION 5.7 ; END LIBRARY".utf8))
        #expect(document.wireExtensionAtPinIsDisabled == nil)
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(document)).wireExtensionAtPinIsDisabled == nil)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["NOWIREEXTENSIONATPIN ;", "NOWIREEXTENSIONATPIN YES ;", "NOWIREEXTENSIONATPIN ON OFF ;",
                      "NOWIREEXTENSIONATPIN ON ; NOWIREEXTENSIONATPIN ON ;",
                      "LAYER m1 TYPE ROUTING ; NOWIREEXTENSIONATPIN ON ; END m1"])
    func malformedPolicyIsRefused(_ body: String) {
        #expect(throws: LEFError.self) { try LEFLibraryReader.read(Data("VERSION 5.7 ; \(body) END LIBRARY".utf8)) }
    }
}
