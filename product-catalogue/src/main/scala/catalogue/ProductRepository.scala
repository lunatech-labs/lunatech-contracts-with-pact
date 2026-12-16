package catalogue

import cats.effect.IO

import java.util.concurrent.atomic.AtomicReference

/** An in-memory product store. All products are invented for this demo. */
final class ProductRepository(initial: Map[String, Product]):
  private val products = AtomicReference(initial)

  def find(id: String): IO[Option[Product]] = IO(products.get().get(id))

  // Used by the provider-state setup in the pact verification.
  def save(product: Product): Unit = products.updateAndGet(_.updated(product.id, product))
  def delete(id: String): Unit     = products.updateAndGet(_ - id)

object ProductRepository:
  val sampleProducts: List[Product] = List(
    Product("p-1001", "Moon Lamp", 1999, "EUR", true),
    Product("p-1002", "Rocket Mug", 1250, "EUR", true),
    Product("p-1003", "Star Map Poster", 899, "EUR", false)
  )

  def withSampleData(): ProductRepository = ProductRepository(sampleProducts.map(p => p.id -> p).toMap)
