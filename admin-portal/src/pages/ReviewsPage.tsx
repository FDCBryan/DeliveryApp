import { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import { listReviews } from '../lib/data';
import { averageStars, starsText } from '../lib/reviews';
import type { Review } from '../lib/types';

/** Customers' ratings: every store's for admins (/reviews), one store's for its owners. */
export default function ReviewsPage() {
  const { storeID } = useParams();
  const [reviews, setReviews] = useState<Review[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    setReviews(null);
    setError(null);
    listReviews(storeID).then(setReviews).catch((e) => setError(e.message));
  }, [storeID]);

  const average = reviews ? averageStars(reviews.map((r) => r.storeStars)) : null;

  return (
    <>
      <h1>Reviews</h1>
      <p className="muted">
        Customers rate the store, and the courier if there was one, after each delivered or collected order. The latest 100 are shown.
      </p>
      {error && <p className="error">{error}</p>}
      <div className="card">
        {!reviews ? (
          <p className="muted">Loading…</p>
        ) : reviews.length === 0 ? (
          <p className="muted">No reviews yet.</p>
        ) : (
          <>
            {average !== null && (
              <p>
                <span className="stars">{starsText(Math.round(average))}</span>{' '}
                <b>{average.toFixed(1)}</b> <span className="muted">from {reviews.length} review{reviews.length === 1 ? '' : 's'}</span>
              </p>
            )}
            <table>
              <thead>
                <tr>
                  <th>Date</th>
                  {!storeID && <th>Store</th>}
                  <th>Customer</th>
                  <th>Store</th>
                  <th>Courier</th>
                  <th>Comment</th>
                </tr>
              </thead>
              <tbody>
                {reviews.map((review) => (
                  <tr key={review.id}>
                    <td>{review.createdAt.toLocaleDateString([], { month: 'short', day: 'numeric' })}</td>
                    {!storeID && <td>{review.storeName}</td>}
                    <td>{review.customerName}</td>
                    <td><span className="stars" title={`${review.storeStars} of 5`}>{starsText(review.storeStars)}</span></td>
                    <td>
                      {review.courierStars
                        ? <><span className="stars" title={`${review.courierStars} of 5`}>{starsText(review.courierStars)}</span> <span className="muted small">{review.courierName}</span></>
                        : <span className="muted">Pickup</span>}
                    </td>
                    <td>{review.comment ?? <span className="muted">–</span>}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </>
        )}
      </div>
    </>
  );
}
