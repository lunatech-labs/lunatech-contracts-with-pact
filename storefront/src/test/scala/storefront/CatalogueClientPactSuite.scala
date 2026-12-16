package storefront

import au.com.dius.pact.consumer.ConsumerPactBuilder
import au.com.dius.pact.consumer.dsl.PactDslJsonBody
import au.com.dius.pact.core.model.RequestResponsePact
import cats.effect.IO
import munit.CatsEffectSuite
import org.http4s.Uri
import org.http4s.ember.client.EmberClientBuilder
import pact4s.munit.RequestResponsePactForger

/** CONSUMER side of the contract.
  *
  * 1. We declare what the storefront needs from the product catalogue.
  * 2. Pact starts a mock catalogue that answers exactly that.
  * 3. Our REAL CatalogueClient calls the mock. If the client sends something we did not declare, or cannot handle
  *    the declared response, the test fails.
  * 4. Only when every test passes is the contract written to storefront/target/pacts/storefront-product-catalogue.json
  */
class CatalogueClientPactSuite extends CatsEffectSuite with RequestResponsePactForger:

  override val pact: RequestResponsePact =
    ConsumerPactBuilder
      .consumer("storefront")
      .hasPactWith("product-catalogue")
      // Interaction 1: a product that exists
      .`given`("product p-1001 exists")
      .uponReceiving("a request for product p-1001")
      .method("GET")
      .path("/products/p-1001")
      .willRespondWith()
      .status(200)
      .body(
        // Matchers say "any value of this type", so the contract is about the SHAPE, not exact data.
        PactDslJsonBody()
          .stringType("id", "p-1001")
          .stringType("name", "Moon Lamp")
          .intType("priceInCents", 1999)
          .stringType("currency", "EUR")
          .booleanType("inStock", true)
      )
      // Interaction 2: a product that does not exist
      .`given`("product p-9999 does not exist")
      .uponReceiving("a request for product p-9999")
      .method("GET")
      .path("/products/p-9999")
      .willRespondWith()
      .status(404) // no body: the storefront ignores it, so the contract leaves the provider free to change it
      .toPact()

  private def clientFor(mockServerUrl: String) =
    EmberClientBuilder.default[IO].build.map(http => CatalogueClient(http, Uri.unsafeFromString(mockServerUrl)))

  pactTest("reads an existing product") { mockServer =>
    clientFor(mockServer.getUrl).use { client =>
      client.findProduct("p-1001").map { product =>
        assertEquals(product.map(_.name), Some("Moon Lamp"))
        assertEquals(product.map(ProductPage.from).map(_.price), Some("19.99 EUR"))
      }
    }
  }

  pactTest("handles a product that does not exist") { mockServer =>
    clientFor(mockServer.getUrl).use { client =>
      client.findProduct("p-9999").map(product => assertEquals(product, None))
    }
  }
