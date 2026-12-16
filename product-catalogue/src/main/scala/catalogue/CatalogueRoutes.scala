package catalogue

import cats.effect.IO
import io.circe.Json
import org.http4s.HttpRoutes
import org.http4s.circe.CirceEntityEncoder.*
import org.http4s.dsl.io.*

/** The catalogue's HTTP API: GET /products/{id} */
object CatalogueRoutes:
  def apply(repository: ProductRepository): HttpRoutes[IO] =
    HttpRoutes.of[IO] { case GET -> Root / "products" / id =>
      repository.find(id).flatMap {
        case Some(product) => Ok(product)
        case None          => NotFound(Json.obj("error" -> Json.fromString("product not found")))
      }
    }
