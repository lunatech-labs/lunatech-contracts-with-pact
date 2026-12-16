package storefront

import io.circe.Encoder
import io.circe.generic.semiauto.deriveEncoder

/** What a shopper sees on a product page. */
final case class ProductPage(
    name: String,
    price: String,
    availability: String
)

object ProductPage:
  given Encoder[ProductPage] = deriveEncoder

  def from(product: CatalogueProduct): ProductPage =
    ProductPage(
      name = product.name,
      price = s"${BigDecimal(product.priceInCents, 2)} ${product.currency}", // 1999 -> "19.99 EUR", in any locale
      availability = if product.inStock then "In stock" else "Sold out"
    )
