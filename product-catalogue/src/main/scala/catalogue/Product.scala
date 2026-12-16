package catalogue

import io.circe.Encoder
import io.circe.generic.semiauto.deriveEncoder

/** A product, exactly as the catalogue sends it over HTTP.
  *
  * Every field here is part of the catalogue's public API. Which of them are actually *used*, and by whom, is what the
  * consumers' pacts tell us.
  */
final case class Product(
    id: String,
    name: String,
    priceInCents: Int,
    currency: String,
    inStock: Boolean
)

object Product:
  given Encoder[Product] = deriveEncoder
