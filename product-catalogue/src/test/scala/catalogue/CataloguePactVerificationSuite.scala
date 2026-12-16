package catalogue

import cats.effect.{IO, Resource}
import com.comcast.ip4s.*
import munit.CatsEffectSuite
import org.http4s.ember.server.EmberServerBuilder
import org.http4s.server.Server
import pact4s.munit.PactVerifier
import pact4s.provider.*

import java.net.URI
import scala.concurrent.duration.*
import scala.util.Try

/** PROVIDER side of the contract.
  *
  * Fetches every storefront pact the broker says we must honour, replays each recorded request against the real
  * catalogue routes, and checks the real responses against what the consumer expects. With PROVIDER_VERSION set, the
  * result is published to the broker, where can-i-deploy will use it.
  */
class CataloguePactVerificationSuite extends CatsEffectSuite with PactVerifier:

  private val brokerUrl       = sys.env.getOrElse("PACT_BROKER_URL", "http://localhost:9292")
  private val providerVersion = sys.env.get("PROVIDER_VERSION").filter(_.nonEmpty)
  private val providerBranch  = sys.env.getOrElse("PROVIDER_BRANCH", "main")

  // The real application, on a free port, backed by a repository the provider states can control.
  private val repository = ProductRepository(Map.empty)

  private val catalogue = ResourceSuiteLocalFixture[Server](
    "product-catalogue",
    EmberServerBuilder
      .default[IO]
      .withHost(host"127.0.0.1")
      .withPort(port"0")
      .withHttpApp(CatalogueRoutes(repository).orNotFound)
      .withShutdownTimeout(1.second)
      .build
  )
  override def munitFixtures = List(catalogue)

  override def provider: ProviderInfoBuilder =
    ProviderInfoBuilder(
      name = "product-catalogue",
      pactSource = PactSource
        .PactBrokerWithSelectors(brokerUrl)
        .withConsumerVersionSelectors(ConsumerVersionSelectors.mainBranch.deployedOrReleased)
        .withPendingPactsEnabled
    ).withPort(catalogue().address.getPort)
      .withStateChangeFunction {
        // Each interaction in a pact names the state the provider must be in. We set it up here.
        case ProviderState("product p-1001 exists", _) =>
          repository.save(ProductRepository.sampleProducts.head)
        case ProviderState("product p-9999 does not exist", _) =>
          repository.delete("p-9999")
        case ProviderState(unknown, _) =>
          throw new IllegalStateException(s"Unknown provider state: '$unknown'")
      }

  test("product-catalogue honours the contracts of all its consumers") {
    val brokerDown = s"Pact Broker not reachable at $brokerUrl. Run `make demo`, which starts it."
    // Publishing was asked for (make provider-verify): a missing broker is an error, not a skip.
    if providerVersion.isDefined then assert(brokerIsUp, brokerDown) else assume(brokerIsUp, brokerDown)
    verifyPacts(
      providerBranch = Some(Branch(providerBranch)),
      publishVerificationResults = providerVersion.map(PublishVerificationResults(_)),
      verificationTimeout = Some(60.seconds)
    )
  }

  private def brokerIsUp: Boolean =
    Try {
      val connection = URI.create(s"$brokerUrl/diagnostic/status/heartbeat").toURL.openConnection()
      connection.setConnectTimeout(2000)
      connection.setReadTimeout(2000)
      connection.getInputStream.close()
    }.isSuccess
