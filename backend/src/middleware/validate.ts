import type { Request, Response, NextFunction } from 'express';
import { ZodError, type ZodType } from 'zod';

export function validate(schema: ZodType) {
  return (req: Request, res: Response, next: NextFunction) => {
    try {
      req.body = schema.parse(req.body);
      next();
    } catch (err) {
      if (err instanceof ZodError) {
        res.status(400).json({ error: 'Invalid data', details: err.issues });
        return;
      }
      next(err);
    }
  };
}
