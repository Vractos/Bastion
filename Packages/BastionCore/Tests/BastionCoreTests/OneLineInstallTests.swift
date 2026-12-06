import BastionCore
import Testing

@Suite struct OneLineInstallTests {
    @Test func theCommandFetchesTheInstallerFromThePinnedRepository() {
        #expect(UpdateSource.oneLineInstallCommand
            == "curl -fsSL https://raw.githubusercontent.com/Vractos/Bastion/main/scripts/get-bastion.sh | bash")
    }
}
