package storefront

import io.circe.Decoder
import io.circe.generic.semiauto.deriveDecoder

/** What the storefront reads from the product catalogue.
  *
  * Only the fields the storefront actually uses. Anything else the catalogue sends is ignored, so the catalogue may
  * add fields freely. That is exactly what our pact will say.
  */
final case class CatalogueProduct(
    id: String,
    name: String,
    priceInCents: Int,
    currency: String,
    inStock: Boolean
)

object CatalogueProduct:
  given Decoder[CatalogueProduct] = deriveDecoder
