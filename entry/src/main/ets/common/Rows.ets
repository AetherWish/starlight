export class Rows<T> implements IDataSource {
  private rows: T[] = []
  private listeners: DataChangeListener[] = []

  totalCount(): number {
    return this.rows.length
  }

  getData(index: number): T {
    return this.rows[index]
  }

  snapshot(): T[] { return this.rows.slice() }

  replace(rows: T[]): void {
    this.rows = rows
    this.listeners.forEach(listener => listener.onDataReloaded())
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) {
      this.listeners.push(listener)
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter(item => item !== listener)
  }
}
