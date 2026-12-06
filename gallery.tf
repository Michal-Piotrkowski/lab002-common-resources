variable "gallery_reader_ids" {
  description = "Object ID użytkowników z dostępem do odczytu (galeria z lab 7, AcrPull w acr.tf)"
  type        = set(string)
  default     = []
}
