from __future__ import annotations

from dataclasses import dataclass
from typing import Any

import chromadb
from chromadb.api.models.Collection import Collection
from chromadb.config import Settings as ChromaSettings

from app.core.config import get_settings


@dataclass
class RetrievedChunk:
    chunk_id: str
    content: str
    document_id: str
    document_name: str
    course_id: str
    user_id: str
    page_number: int
    chunk_index: int
    distance: float
    bm25_score: float = 0.0
    rrf_score: float = 0.0
    rerank_score: float | None = None


class ChromaVectorStore:
    """Wrapper around ChromaDB PersistentClient for RAG chunk storage & retrieval."""

    def __init__(
        self,
        persist_dir: str | None = None,
        collection_name: str | None = None,
    ) -> None:
        settings = get_settings()
        self.persist_dir = persist_dir or settings.chroma_persist_dir
        self.collection_name = collection_name or settings.chroma_collection_name
        self._client: chromadb.PersistentClient | None = None
        self._collection: Collection | None = None
        self._dim_collections: dict[int, Collection] = {}

    @property
    def client(self) -> chromadb.PersistentClient:
        if self._client is None:
            self._client = chromadb.PersistentClient(
                path=self.persist_dir,
                settings=ChromaSettings(anonymized_telemetry=False),
            )
        return self._client

    @property
    def collection(self) -> Collection:
        if self._collection is None:
            self._collection = self.client.get_or_create_collection(
                name=self.collection_name,
                metadata={"hnsw:space": "cosine"},
            )
        return self._collection

    def get_collection_for_dim(self, dim: int | None) -> Collection:
        """
        Keep default 384d (and test embedders) in `self.collection_name`,
        while routing 768d embeddings (e.g. `gemini-embedding-001`) cleanly to
        a separate collection so vector dimensions never collide.
        """
        if dim is None or dim != 768:
            return self.collection
        if dim not in self._dim_collections:
            self._dim_collections[dim] = self.client.get_or_create_collection(
                name=f"{self.collection_name}_{dim}d",
                metadata={"hnsw:space": "cosine"},
            )
        return self._dim_collections[dim]

    def upsert_chunks(
        self,
        ids: list[str],
        documents: list[str],
        embeddings: list[list[float]],
        metadatas: list[dict[str, Any]],
    ) -> None:
        if not ids:
            return
        dim = len(embeddings[0]) if embeddings and embeddings[0] else None
        col = self.get_collection_for_dim(dim)
        col.upsert(
            ids=ids,
            documents=documents,
            embeddings=embeddings,
            metadatas=metadatas,
        )

    def delete_by_document(self, document_id: str) -> None:
        self.collection.delete(where={"document_id": document_id})
        for col in self._dim_collections.values():
            col.delete(where={"document_id": document_id})

    def delete_by_course(self, course_id: str) -> None:
        self.collection.delete(where={"course_id": course_id})
        for col in self._dim_collections.values():
            col.delete(where={"course_id": course_id})

    def query(
        self,
        query_embedding: list[float],
        user_id: str,
        course_id: str | None = None,
        document_ids: list[str] | None = None,
        top_k: int = 5,
        max_distance: float | None = None,
    ) -> list[RetrievedChunk]:
        if not query_embedding or top_k <= 0:
            return []

        col = self.get_collection_for_dim(len(query_embedding))
        total_count = col.count()
        if total_count == 0:
            return []

        filters: list[dict[str, Any]] = [{"user_id": user_id}]
        if course_id:
            filters.append({"course_id": course_id})
        if document_ids:
            if len(document_ids) == 1:
                filters.append({"document_id": document_ids[0]})
            else:
                filters.append({"document_id": {"$in": document_ids}})

        where: dict[str, Any] = filters[0] if len(filters) == 1 else {"$and": filters}
        n_results = max(1, min(top_k, total_count))

        result = col.query(
            query_embeddings=[query_embedding],
            n_results=n_results,
            where=where,
            include=["documents", "metadatas", "distances"],
        )

        ids_list = (result.get("ids") or [[]])[0]
        docs_list = (result.get("documents") or [[]])[0]
        metas_list = (result.get("metadatas") or [[]])[0]
        dists_list = (result.get("distances") or [[]])[0]

        chunks: list[RetrievedChunk] = []
        for cid, content, meta, dist in zip(ids_list, docs_list, metas_list, dists_list):
            if not meta:
                continue
            distance = float(dist) if dist is not None else 1.0
            if max_distance is not None and distance > max_distance:
                continue
            chunks.append(
                RetrievedChunk(
                    chunk_id=cid,
                    content=content or "",
                    document_id=str(meta.get("document_id", "")),
                    document_name=str(meta.get("document_name", "")),
                    course_id=str(meta.get("course_id", "")),
                    user_id=str(meta.get("user_id", "")),
                    page_number=int(meta.get("page_number", 1)),
                    chunk_index=int(meta.get("chunk_index", 0)),
                    distance=distance,
                )
            )
        return chunks


_vector_store: ChromaVectorStore | None = None


def get_vector_store() -> ChromaVectorStore:
    global _vector_store
    if _vector_store is None:
        _vector_store = ChromaVectorStore()
    return _vector_store
